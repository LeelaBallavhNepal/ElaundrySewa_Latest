using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Globalization;
using System.Security.Claims;
using System.Threading.Channels;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>The Android channels the app creates. Each shows as its own switch in the phone's settings.</summary>
    public static class PushChannel
    {
        public const string NewOrders = "new_orders";
        public const string OrderUpdates = "order_updates";
        public const string Offers = "offers";
        public const string Alerts = "alerts";
    }

    /// <summary>One push: the same words as the in-app notification, with an optional picture (a public https address).</summary>
    public record PushMessage(string Title, string Body, IReadOnlyDictionary<string, string> Data, string Channel = PushChannel.NewOrders, string? ImageUrl = null);

    /// <summary>Sends pushes to everyone's phones in the background, so no request waits for Firebase.</summary>
    public class PushQueue : BackgroundService
    {
        private readonly Channel<(string[] Users, PushMessage Message)> _queue =
            Channel.CreateBounded<(string[], PushMessage)>(new BoundedChannelOptions(5000) { FullMode = BoundedChannelFullMode.DropOldest });
        private readonly IServiceScopeFactory _scopes;
        private readonly IPushSender _push;
        private readonly ILogger<PushQueue> _logger;

        public PushQueue(IServiceScopeFactory scopes, IPushSender push, ILogger<PushQueue> logger) { _scopes = scopes; _push = push; _logger = logger; }

        public bool Enabled => _push.Enabled;

        public void Queue(IEnumerable<string> users, PushMessage message)
        {
            var list = users.Distinct().ToArray();
            if (_push.Enabled && list.Length > 0) _queue.Writer.TryWrite((list, message));
        }

        protected override async Task ExecuteAsync(CancellationToken stop)
        {
            await foreach (var (users, message) in _queue.Reader.ReadAllAsync(stop))
            {
                try
                {
                    using var scope = _scopes.CreateScope();
                    var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
                    // Large audiences (offers) are read in pieces so one query never holds thousands of ids.
                    foreach (var chunk in users.Chunk(500))
                    {
                        var tokens = await db.DeviceTokens.AsNoTracking().Where(d => chunk.Contains(d.UserId)).Select(d => d.Token).ToListAsync(stop);
                        var gone = new List<string>();
                        foreach (var token in tokens)
                            if (await _push.Send(token, message, stop) == PushResult.Unregistered) gone.Add(token);
                        if (gone.Count > 0) await db.DeviceTokens.Where(d => gone.Contains(d.Token)).ExecuteDeleteAsync(stop);
                    }
                }
                catch (Exception e) when (e is not OperationCanceledException)
                {
                    _logger.LogError(e, "Push failed: {Title}", message.Title);
                }
            }
        }
    }

    /// <summary>
    /// Writes the in-app notifications and sends the matching pushes: short and friendly, like quick-commerce apps.
    /// Without Firebase the notification centre in the app still gets every entry.
    /// </summary>
    public class Notifier
    {
        /// <summary>A customer gets at most one offer push in this time, however many the admin sends.</summary>
        public static readonly TimeSpan OfferGap = TimeSpan.FromHours(20);

        private readonly PushQueue _queue;
        private readonly PushOptions _options;
        public Notifier(PushQueue queue, IOptions<PushOptions> options) { _queue = queue; _options = options.Value; }

        /// <summary>Customers who can sign in: blocked accounts get no offers.</summary>
        public static IQueryable<string> Customers(ApplicationDbContext db)
        {
            var now = DateTimeOffset.UtcNow;
            return ClientList.Query(db, laundry: false).Where(u => u.LockoutEnd == null || u.LockoutEnd < now).Select(u => u.Id);
        }

        public static async Task<NotificationPrefs> Prefs(ApplicationDbContext db, string userId) =>
            await db.NotificationPrefs.AsNoTracking().SingleOrDefaultAsync(p => p.UserId == userId) ?? new NotificationPrefs { UserId = userId };

        /// <summary>Called after an order moves on. <paramref name="by"/> is who moved it.</summary>
        public async Task OrderMoved(ApplicationDbContext db, Guid orderId, OrderStatus to, string by)
        {
            var o = await db.Orders.AsNoTracking().Where(o => o.Id == orderId)
                .Select(o => new OrderFacts(o.Id, o.User.Id, o.ServicerId, o.ShopName, o.AtCounter, o.PickupNow, o.PickupFrom, o.PickupTo, o.DeliveryFrom, o.DeliveryTo,
                    o.Items.Sum(i => i.ItemCount)))
                .SingleOrDefaultAsync();
            if (o == null) return;
            // A customer who cancels needs no notification about it.
            var own = to == OrderStatus.Cancelled && by == o.CustomerId;
            if (!own && OrderText(o, to) is var (title, body, action) && title != "")
                await Add(db, o.CustomerId, "order", title, body, PushChannel.OrderUpdates, orderId: o.Id, action: action);
            // A friend's first delivered order: the customer who invited them hears about their coins.
            if (to == OrderStatus.Completed)
            {
                var byId = Referrals.ReferrerEntry(o.CustomerId);
                var reward = await db.CoinEntries.AsNoTracking().Where(c => c.Id == byId && c.OrderId == orderId).Select(c => new { c.UserId, c.Coins }).SingleOrDefaultAsync();
                var friend = await db.Users.Where(u => u.Id == o.CustomerId).Select(u => u.FirstName).SingleOrDefaultAsync();
                if (reward != null)
                    await Add(db, reward.UserId, "order", $"+{reward.Coins} coins! {friend ?? "Your friend"} joined you 🎉",
                        $"{friend ?? "Your friend"}'s first order is done. Invite more friends to earn more.", PushChannel.OrderUpdates, action: "coins");
            }
            // The laundry hears when the customer calls an order off.
            if (to == OrderStatus.Cancelled && by == o.CustomerId && o.ServicerId != null)
                await Add(db, o.ServicerId, "alert", $"Order {OrderView.Number(o.Id)} cancelled 🙅",
                    "The customer called it off before pickup. Your fee is back in your wallet.", PushChannel.Alerts, orderId: o.Id, action: "jobs");
        }

        public record OrderFacts(Guid Id, string CustomerId, string? ServicerId, string? Shop, bool AtCounter, bool PickupNow,
            DateTime? PickupFrom, DateTime? PickupTo, DateTime? DeliveryFrom, DateTime? DeliveryTo, int Pieces);

        static string Time(DateTime t) => t.ToString("h:mm tt", CultureInfo.InvariantCulture);
        static string Slot(DateTime? from, DateTime? to) =>
            from is DateTime f && to is DateTime t
                ? (f.Date == DateTime.Today ? "today" : f.Date == DateTime.Today.AddDays(1) ? "tomorrow" : f.ToString("ddd d MMM", CultureInfo.InvariantCulture)) + $", {Time(f)} – {Time(t)}"
                : "soon";

        /// <summary>
        /// What the customer reads at each step: a short playful title with one emoji, and one useful fact.
        /// The delivery PIN is never put in a notification, because the lock screen shows it to anyone.
        /// </summary>
        public static (string Title, string Body, string Action) OrderText(OrderFacts o, OrderStatus to)
        {
            var shop = o.Shop ?? "Your laundry";
            var n = OrderView.Number(o.Id);
            var pieces = o.Pieces == 1 ? "1 piece" : $"{o.Pieces} pieces";
            return to switch
            {
                // Only an order paid online reaches this step by a move: cash orders start here.
                OrderStatus.Confirmed => ("Payment received 💳", $"{n} is paid. We've sent it to {shop}.", "track"),
                OrderStatus.ForPickup => ("Your laundry is in good hands 🧺",
                    o.PickupNow ? $"{shop} accepted {n}. A rider will come by {Time(o.PickupTo ?? DateTime.Now)}." : $"{shop} accepted {n}. Pickup {Slot(o.PickupFrom, o.PickupTo)}.", "track"),
                OrderStatus.PickedUp => o.AtCounter
                    ? ("Got your clothes 👕", $"{shop} has your {pieces}. We'll tell you when they're ready.", "track")
                    : ("Clothes picked up ✅", $"Your {pieces} are off to {shop}. Sit back, we've got this.", "track"),
                OrderStatus.Washing => ("Bubble bath time 🫧", $"{shop} is cleaning your {pieces} now.", "track"),
                OrderStatus.Ready => o.AtCounter
                    ? ("Fresh and ready to collect ✨", $"Your {pieces} are waiting at {shop}. Bring your PIN from the app.", "track")
                    : ("Fresh, folded and ready ✨", $"{n} is ready. Delivery {Slot(o.DeliveryFrom, o.DeliveryTo)}.", "track"),
                OrderStatus.InDelivery => ("Out for delivery 🛵💨", "Your clothes are on the way. Keep your delivery PIN from the app handy.", "track"),
                OrderStatus.Completed => ("Delivered! Smell that freshness 🌸", $"How did {shop} do? Tap to rate your order.", "order"),
                OrderStatus.Cancelled => ("Order cancelled", $"{n} was cancelled and you pay nothing.", "order"),
                _ => ("", "", ""),
            };
        }

        /// <summary>The rider has set off to pick up: the customer can follow along.</summary>
        public Task RiderOnTheWay(ApplicationDbContext db, string customerId, Guid orderId, string? shop) =>
            Add(db, customerId, "order", "Rider on the way 🛵", $"{shop ?? "Your laundry"} is heading over to pick up your clothes. Track live.",
                PushChannel.OrderUpdates, orderId: orderId, action: "track");

        public async Task NewRating(ApplicationDbContext db, string laundryId, Guid orderId, int stars) =>
            await Add(db, laundryId, "alert", stars >= 4 ? $"{new string('⭐', stars)} from a customer" : $"New {stars}-star rating",
                stars >= 4 ? $"{OrderView.Number(orderId)} loved your work. Keep it up!" : $"See what the customer said about {OrderView.Number(orderId)}.",
                PushChannel.Alerts, orderId: orderId, action: "reviews");

        public Task WalletLow(ApplicationDbContext db, string laundryId, string message) =>
            Add(db, laundryId, "alert", "Fee wallet running low 🪫", message, PushChannel.Alerts, action: "wallet");

        public Task LaundrySignedUp(ApplicationDbContext db, string name) =>
            ToAdmins(db, "New laundry wants in 🏪", $"{name} signed up and is waiting for your approval.", "approvals");

        /// <summary>An alert for every admin, for example a laundry waiting for approval or a withdrawal to pay.</summary>
        public async Task ToAdmins(ApplicationDbContext db, string title, string body, string action)
        {
            var admins = await (from ur in db.UserRoles join r in db.Roles on ur.RoleId equals r.Id where r.Name == "Admin" select ur.UserId).ToListAsync();
            foreach (var admin in admins)
                await Add(db, admin, "alert", title, body, PushChannel.Alerts, action: action);
        }

        public Task WithdrawalDecided(ApplicationDbContext db, Withdrawal w) => w.Status == WithdrawalStatus.Paid
            ? Add(db, w.LaundryId, "alert", $"{Rupees((double)w.Amount)} is on its way 🏦", $"We paid your withdrawal to {Withdrawals.Destination(w)}. Reference {w.Reference}.", PushChannel.Alerts, action: "wallet")
            : Add(db, w.LaundryId, "alert", "Withdrawal not paid", $"{Rupees((double)w.Amount)} is back in your wallet. {w.Reference}", PushChannel.Alerts, action: "wallet");

        /// <summary>Zepto-style price: "₹151 ₹2̶1̶0̶". Pushes can't style text, so the old price is struck with a combining stroke.</summary>
        public static string Struck(string text) => string.Concat(text.Select(c => c == ' ' ? " " : $"{c}\u0336"));
        public static string Rupees(double r) => "₹" + r.ToString(r % 1 == 0 ? "0" : "0.00", CultureInfo.InvariantCulture);
        public static string OfferBody(string item, double price, double? oldPrice) =>
            $"Get {item} @ {Rupees(price)}" + (oldPrice > price ? " " + Struck(Rupees(oldPrice.Value)) : "");

        /// <summary>A picture is pushed only when the server knows its public https address.</summary>
        public string? PublicUrl(string? path) =>
            path == null || string.IsNullOrWhiteSpace(_options.PublicBaseUrl) || !_options.PublicBaseUrl.StartsWith("https://") ? null
                : $"{_options.PublicBaseUrl.TrimEnd('/')}/api/mobile/{path}";

        /// <summary>
        /// Sends an offer to customers who allow offers and haven't had one recently.
        /// With <paramref name="onlyTo"/> it goes to that one person, for a test on the admin's own phone.
        /// </summary>
        public async Task<int> SendOffer(ApplicationDbContext db, string title, string body, string? picture, string? onlyTo)
        {
            List<string> to;
            if (onlyTo != null) to = new() { onlyTo };
            else
            {
                var since = DateTime.UtcNow - OfferGap;
                var customers = Customers(db);
                to = await customers.Where(id => !db.NotificationPrefs.Any(p => p.UserId == id && (!p.Offers || p.LastOfferUtc > since))).ToListAsync();
            }
            if (to.Count == 0) return 0;
            var now = DateTime.UtcNow;
            db.Notifications.AddRange(to.Select(u => new AppNotification
            {
                Id = Guid.NewGuid(), UserId = u, Kind = "offer", Title = title, Body = body, Image = picture, Action = "deals", CreatedUtc = now,
            }));
            await db.SaveChangesAsync();
            if (onlyTo == null)
            {
                // Remember the push so the next offer waits its turn. People without a row get one.
                var have = await db.NotificationPrefs.Where(p => to.Contains(p.UserId)).Select(p => p.UserId).ToListAsync();
                db.NotificationPrefs.AddRange(to.Except(have).Select(u => new NotificationPrefs { UserId = u, LastOfferUtc = now }));
                await db.SaveChangesAsync();
                foreach (var chunk in have.Chunk(500))
                    await db.NotificationPrefs.Where(p => chunk.Contains(p.UserId)).ExecuteUpdateAsync(s => s.SetProperty(p => p.LastOfferUtc, now));
            }
            _queue.Queue(to, new PushMessage(title, body, new Dictionary<string, string> { ["type"] = "offer", ["action"] = "deals" }, PushChannel.Offers, PublicUrl(picture)));
            return to.Count;
        }

        /// <summary>Saves the entry, then pushes it unless the person turned that kind off.</summary>
        public async Task Add(ApplicationDbContext db, string userId, string kind, string title, string body, string channel,
            Guid? orderId = null, string? action = null, string? image = null)
        {
            var prefs = await Prefs(db, userId);
            if (kind == "offer" && !prefs.Offers) return;
            db.Notifications.Add(new AppNotification
            {
                Id = Guid.NewGuid(), UserId = userId, Kind = kind, Title = title, Body = body, Image = image, OrderId = orderId, Action = action, CreatedUtc = DateTime.UtcNow,
            });
            await db.SaveChangesAsync();
            var wanted = kind switch { "order" => prefs.OrderUpdates, "alert" => prefs.Alerts, _ => prefs.Offers };
            if (!wanted) return;
            var data = new Dictionary<string, string> { ["type"] = kind, ["action"] = action ?? "" };
            if (orderId != null) data["orderId"] = orderId.Value.ToString();
            _queue.Queue(new[] { userId }, new PushMessage(title, body, data, channel, PublicUrl(image)));
        }
    }

    public class PrefsRequest
    {
        public bool? OrderUpdates { get; set; }
        public bool? Offers { get; set; }
        public bool? Alerts { get; set; }
    }

    public class ReadRequest
    {
        /// <summary>Empty marks everything read.</summary>
        public List<Guid>? Ids { get; set; }
    }

    [ApiController, Route("api/mobile/notifications"), MobileAuthorize]
    public class MobileNotificationsController : ControllerBase
    {
        private const int Keep = 60;
        private readonly ApplicationDbContext _db;
        public MobileNotificationsController(ApplicationDbContext db) { _db = db; }
        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        private IQueryable<AppNotification> Mine => _db.Notifications.Where(n => n.UserId == UserId);

        [HttpGet]
        public async Task<IActionResult> List([FromServices] PushQueue queue)
        {
            var items = await Mine.AsNoTracking().OrderByDescending(n => n.CreatedUtc).Take(Keep).ToListAsync();
            // Older entries are tidied away so the list stays quick.
            if (items.Count == Keep)
            {
                var oldest = items[^1].CreatedUtc;
                await Mine.Where(n => n.CreatedUtc < oldest).ExecuteDeleteAsync();
            }
            return Ok(new
            {
                unread = items.Count(n => n.ReadUtc == null),
                push = queue.Enabled,
                prefs = Prefs(await Notifier.Prefs(_db, UserId)),
                items = items.Select(n => new { n.Id, n.Kind, n.Title, n.Body, image = n.Image, n.OrderId, n.Action, at = n.CreatedUtc, read = n.ReadUtc != null }),
            });
        }

        /// <summary>Small: the app asks for it every so often to keep the bell's badge right.</summary>
        [HttpGet("unread")]
        public async Task<IActionResult> Unread() => Ok(new { count = await Mine.CountAsync(n => n.ReadUtc == null) });

        [HttpPost("read")]
        public async Task<IActionResult> Read(ReadRequest input)
        {
            var q = Mine.Where(n => n.ReadUtc == null);
            if (input.Ids is { Count: > 0 } ids) q = q.Where(n => ids.Contains(n.Id));
            var now = DateTime.UtcNow;
            await q.ExecuteUpdateAsync(s => s.SetProperty(n => n.ReadUtc, now));
            return Ok(new { count = await Mine.CountAsync(n => n.ReadUtc == null) });
        }

        private static object Prefs(NotificationPrefs p) => new { orderUpdates = p.OrderUpdates, offers = p.Offers, alerts = p.Alerts };

        [HttpPost("prefs")]
        public async Task<IActionResult> SavePrefs(PrefsRequest input)
        {
            var p = await _db.NotificationPrefs.SingleOrDefaultAsync(p => p.UserId == UserId);
            if (p == null) _db.NotificationPrefs.Add(p = new NotificationPrefs { UserId = UserId });
            p.OrderUpdates = input.OrderUpdates ?? p.OrderUpdates;
            p.Offers = input.Offers ?? p.Offers;
            p.Alerts = input.Alerts ?? p.Alerts;
            await _db.SaveChangesAsync();
            return Ok(Prefs(p));
        }
    }

    public class OfferPushRequest : IValidatableObject
    {
        [Required(ErrorMessage = "Write a title."), StringLength(60)] public string Title { get; set; } = "";
        /// <summary>The service or item on offer, like "Dry clean · Saree".</summary>
        [Required(ErrorMessage = "Name the service."), StringLength(70)] public string Item { get; set; } = "";
        [Required(ErrorMessage = "Enter the offer price."), Range(1, 100000)] public double? Price { get; set; }
        [Range(1, 100000)] public double? OldPrice { get; set; }
        /// <summary>An offer whose picture goes with the push.</summary>
        public Guid? OfferId { get; set; }
        /// <summary>Send only to the admin's own phone first.</summary>
        public bool Test { get; set; }

        public IEnumerable<ValidationResult> Validate(ValidationContext context)
        {
            if (OldPrice != null && OldPrice <= Price) yield return new ValidationResult("The old price must be more than the offer price.", new[] { nameof(OldPrice) });
        }
    }

    [ApiController, Route("api/mobile/admin/push"), MobileAuthorize(Roles = "Admin")]
    public class MobilePushAdminController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly Notifier _notify;
        public MobilePushAdminController(ApplicationDbContext db, Notifier notify) { _db = db; _notify = notify; }
        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        /// <summary>How many customers an offer would reach now.</summary>
        [HttpGet("audience")]
        public async Task<IActionResult> Audience([FromServices] PushQueue queue)
        {
            var since = DateTime.UtcNow - Notifier.OfferGap;
            var customers = Notifier.Customers(_db);
            return Ok(new
            {
                customers = await customers.CountAsync(),
                reachable = await customers.CountAsync(id => !_db.NotificationPrefs.Any(p => p.UserId == id && (!p.Offers || p.LastOfferUtc > since))),
                push = queue.Enabled,
            });
        }

        [HttpPost("offer")]
        public async Task<IActionResult> Offer(OfferPushRequest input)
        {
            string? picture = null;
            if (input.OfferId is Guid offerId)
            {
                var v = await _db.Offers.Where(o => o.Id == offerId && o.Picture != null).Select(o => o.PictureVersion).SingleOrDefaultAsync();
                if (v != null) picture = $"offers/{offerId}/picture?v={v:N}";
            }
            var body = Notifier.OfferBody(input.Item.Trim(), input.Price!.Value, input.OldPrice);
            var sent = await _notify.SendOffer(_db, input.Title.Trim(), body, picture, input.Test ? UserId : null);
            return Ok(new { sent, title = input.Title.Trim(), body });
        }
    }
}
