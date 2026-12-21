using ELaundry.Web.Data;
using Google.Apis.Auth.OAuth2;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Net;
using System.Net.Http.Headers;
using System.Text.Json;
using System.Threading.Channels;

namespace ELaundry.Web.Mobile
{
    /// <summary>
    /// Firebase Cloud Messaging settings. Without a project id and a service account, no push is sent
    /// and laundries still see new orders in the app while it is open.
    /// </summary>
    public class PushOptions
    {
        public string? ProjectId { get; set; }
        /// <summary>Path to the service account JSON file downloaded from the Firebase console.</summary>
        public string? ServiceAccountFile { get; set; }
        /// <summary>The same JSON as text, for hosts where a file is awkward (an environment variable).</summary>
        public string? ServiceAccountJson { get; set; }
        /// <summary>The site's public https address, like https://elaundrysewa.com. Pushes carry offer pictures only when it is set.</summary>
        public string? PublicBaseUrl { get; set; }
    }

    public enum PushResult { Sent, Unregistered, Failed }

    public interface IPushSender
    {
        bool Enabled { get; }
        Task<PushResult> Send(string token, PushMessage message, CancellationToken ct);
    }

    /// <summary>Used until Firebase is set up.</summary>
    public class NoPushSender : IPushSender
    {
        public bool Enabled => false;
        public Task<PushResult> Send(string token, PushMessage message, CancellationToken ct) => Task.FromResult(PushResult.Failed);
    }

    /// <summary>Sends through the FCM HTTP v1 API, which reaches both Android and iPhone.</summary>
    public class FcmPushSender : IPushSender
    {
        private readonly HttpClient _http;
        private readonly string _projectId;
        private readonly ITokenAccess _credential;
        private readonly ILogger<FcmPushSender> _logger;

        public FcmPushSender(HttpClient http, IOptions<PushOptions> options, ILogger<FcmPushSender> logger)
        {
            _http = http;
            _logger = logger;
            var o = options.Value;
            _projectId = o.ProjectId!;
            var json = !string.IsNullOrWhiteSpace(o.ServiceAccountJson) ? o.ServiceAccountJson! : File.ReadAllText(o.ServiceAccountFile!);
            _credential = GoogleCredential.FromJson(json).CreateScoped("https://www.googleapis.com/auth/firebase.messaging");
        }

        public bool Enabled => true;

        /// <summary>The body FCM gets. A picture shows on Android by itself; on iPhone it needs a notification service extension.</summary>
        public static object Body(string token, PushMessage m) => new
        {
            message = new
            {
                token,
                notification = new { title = m.Title, body = m.Body, image = m.ImageUrl },
                data = m.Data,
                android = new
                {
                    // Offers can wait; order updates and new orders should show at once.
                    priority = m.Channel == PushChannel.Offers ? "NORMAL" : "HIGH",
                    notification = new { channel_id = m.Channel, sound = "default", image = m.ImageUrl },
                },
                apns = new
                {
                    // APNs keys have hyphens, so they are written as a dictionary.
                    payload = new
                    {
                        aps = new Dictionary<string, object>
                        {
                            ["sound"] = "default",
                            ["thread-id"] = m.Channel,
                            ["mutable-content"] = m.ImageUrl == null ? 0 : 1,
                        },
                    },
                    fcm_options = m.ImageUrl == null ? null : new { image = m.ImageUrl },
                },
            },
        };

        private static readonly JsonSerializerOptions Json = new()
        {
            DefaultIgnoreCondition = System.Text.Json.Serialization.JsonIgnoreCondition.WhenWritingNull,
        };

        public async Task<PushResult> Send(string token, PushMessage m, CancellationToken ct)
        {
            using var request = new HttpRequestMessage(HttpMethod.Post, $"https://fcm.googleapis.com/v1/projects/{_projectId}/messages:send")
            {
                Content = JsonContent.Create(Body(token, m), options: Json),
            };
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", await _credential.GetAccessTokenForRequestAsync(cancellationToken: ct));
            using var response = await _http.SendAsync(request, ct);
            if (response.IsSuccessStatusCode) return PushResult.Sent;
            var text = await response.Content.ReadAsStringAsync(ct);
            // The phone uninstalled the app or the token expired: forget it.
            if (response.StatusCode == HttpStatusCode.NotFound || text.Contains("UNREGISTERED")) return PushResult.Unregistered;
            _logger.LogWarning("Push failed with {Status}: {Body}", (int)response.StatusCode, text.Length > 500 ? text[..500] : text);
            return PushResult.Failed;
        }
    }

    /// <summary>
    /// Tells laundries about a new order without slowing down the customer's checkout:
    /// orders are queued and the pushes are sent in the background.
    /// </summary>
    public class NewOrderAlerts : BackgroundService
    {
        private readonly Channel<Guid> _queue = Channel.CreateBounded<Guid>(new BoundedChannelOptions(1000) { FullMode = BoundedChannelFullMode.DropOldest });
        private readonly IServiceScopeFactory _scopes;
        private readonly IPushSender _push;
        private readonly ILogger<NewOrderAlerts> _logger;

        public NewOrderAlerts(IServiceScopeFactory scopes, IPushSender push, ILogger<NewOrderAlerts> logger)
        {
            _scopes = scopes; _push = push; _logger = logger;
        }

        public void Queue(Guid orderId)
        {
            if (_push.Enabled) _queue.Writer.TryWrite(orderId);
        }

        protected override async Task ExecuteAsync(CancellationToken stop)
        {
            await foreach (var id in _queue.Reader.ReadAllAsync(stop))
            {
                try
                {
                    await Send(id, stop);
                }
                catch (Exception e) when (e is not OperationCanceledException)
                {
                    _logger.LogError(e, "New order alert failed for {Order}", id);
                }
            }
        }

        private async Task Send(Guid id, CancellationToken ct)
        {
            using var scope = _scopes.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
            var order = await db.Orders.AsNoTracking().Include(o => o.Items).Include(o => o.Address).SingleOrDefaultAsync(o => o.Id == id, ct);
            if (order == null || order.ServicerId != null || order.Address == null) return;
            // Laundries that turned alerts off in the app still see new orders while it is open.
            var laundries = await Recipients(db, order.ShopId).Where(id => !db.NotificationPrefs.Any(p => p.UserId == id && !p.Alerts)).ToListAsync(ct);
            var tokens = await db.DeviceTokens.AsNoTracking().Where(d => laundries.Contains(d.UserId)).Select(d => d.Token).ToListAsync(ct);
            if (tokens.Count == 0) return;

            var (title, body) = Text(order);
            var message = new PushMessage(title, body, new Dictionary<string, string> { ["type"] = "new_order", ["orderId"] = order.Id.ToString() }, PushChannel.NewOrders);
            var gone = new List<string>();
            foreach (var token in tokens)
                if (await _push.Send(token, message, ct) == PushResult.Unregistered) gone.Add(token);
            if (gone.Count > 0) await db.DeviceTokens.Where(d => gone.Contains(d.Token)).ExecuteDeleteAsync(ct);
        }

        /// <summary>The chosen laundry, or every approved laundry with an open shop when the customer chose none.</summary>
        public static IQueryable<string> Recipients(ApplicationDbContext db, string? shopId) =>
            shopId != null
                ? db.Users.Where(u => u.Id == shopId && u.IsActive).Select(u => u.Id)
                : Shops.Open(db).Select(s => s.LaundryId);

        public static (string Title, string Body) Text(Orders order)
        {
            var pieces = order.Items.Sum(i => i.ItemCount);
            var pickup = order.PickupNow ? "pickup now"
                : order.PickupFrom is DateTime p ? $"pickup {p:ddd d MMM, h tt}" : "pickup to arrange";
            var area = order.Address == null ? "" : $" · {order.Address.City}";
            return (order.PickupNow ? $"New order, pickup now! ⚡ {OrderView.Number(order.Id)}" : $"New order nearby 🔔 {OrderView.Number(order.Id)}",
                $"{pieces} {(pieces == 1 ? "piece" : "pieces")} · {pickup}{area}. Tap to accept.");
        }
    }

    public class DeviceRequest
    {
        [Required, StringLength(512, MinimumLength = 20)] public string Token { get; set; } = "";
        [RegularExpression("^(android|ios)$")] public string Platform { get; set; } = "android";
    }

    public class DeviceRemoveRequest
    {
        [Required, StringLength(512)] public string Token { get; set; } = "";
    }

    /// <summary>Phones register here to get push notifications for the signed-in account.</summary>
    [ApiController, Route("api/mobile/devices"), MobileAuthorize]
    public class MobileDevicesController : ControllerBase
    {
        private const int MaxPerAccount = 10;
        private readonly ApplicationDbContext _db;
        public MobileDevicesController(ApplicationDbContext db) { _db = db; }

        private string UserId => User.FindFirst(System.Security.Claims.ClaimTypes.NameIdentifier)!.Value;

        [HttpPost]
        public async Task<IActionResult> Register(DeviceRequest input, [FromServices] IPushSender push)
        {
            var token = input.Token.Trim();
            // A phone keeps its token when someone else signs in on it, so the token moves to the new account.
            var device = await _db.DeviceTokens.SingleOrDefaultAsync(d => d.Token == token);
            if (device == null) _db.DeviceTokens.Add(device = new DeviceToken { Id = Guid.NewGuid(), Token = token });
            (device.UserId, device.Platform, device.UpdatedUtc) = (UserId, input.Platform, DateTime.UtcNow);
            try
            {
                await _db.SaveChangesAsync();
            }
            catch (DbUpdateException)
            {
                // The same phone registered twice at once: the other request saved it.
                _db.ChangeTracker.Clear();
            }
            var old = await _db.DeviceTokens.Where(d => d.UserId == UserId).OrderByDescending(d => d.UpdatedUtc).Skip(MaxPerAccount).Select(d => d.Id).ToListAsync();
            if (old.Count > 0) await _db.DeviceTokens.Where(d => old.Contains(d.Id)).ExecuteDeleteAsync();
            return Ok(new { push = push.Enabled });
        }

        /// <summary>Called when signing out, so the phone stops getting this account's alerts.</summary>
        [HttpPost("remove")]
        public async Task<IActionResult> Remove(DeviceRemoveRequest input)
        {
            await _db.DeviceTokens.Where(d => d.Token == input.Token.Trim() && d.UserId == UserId).ExecuteDeleteAsync();
            return NoContent();
        }
    }
}
