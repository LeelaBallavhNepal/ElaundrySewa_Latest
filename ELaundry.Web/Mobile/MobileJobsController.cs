using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    public class AdvanceRequest
    {
        /// <summary>The status the servicer was looking at, so a stale screen can't skip a step.</summary>
        public string From { get; set; } = "";
        public string? Pin { get; set; }
        /// <summary>Continue although some tagged pieces were not scanned, for example after a label came off.</summary>
        public bool SkipScan { get; set; }
        /// <summary>At pickup: the donated pieces counted and taken. Leave it out to take as many as the customer said.</summary>
        [Range(0, 100)] public int? Donated { get; set; }
    }

    public class ScanTagRequest
    {
        [Required, StringLength(40)] public string Code { get; set; } = "";
    }

    [Route("api/mobile/jobs")]
    public class MobileJobsController : LaundryController
    {
        private readonly ApplicationDbContext _db;
        private readonly Notifier _notify;
        public MobileJobsController(ApplicationDbContext db, IOptions<MobileOptions> options, Notifier notify) : base(db, options) { _db = db; _notify = notify; }

        [HttpGet]
        public async Task<IActionResult> List(string view = "available")
        {
            var query = _db.Orders.AsNoTracking().Include(o => o.Items).Include(o => o.Address).Include(o => o.User).AsQueryable();
            query = view switch
            {
                "available" => Dashboards.Available(_db, UserId).Include(o => o.Items).Include(o => o.Address).Include(o => o.User).OrderBy(o => o.PickupFrom),
                "done" => query.Where(o => o.ServicerId == UserId
                    && (o.OrderStatus == OrderStatus.Completed || o.OrderStatus == OrderStatus.Cancelled)).OrderByDescending(o => o.LastUpdatedOn),
                _ => query.Where(o => o.ServicerId == UserId
                    && o.OrderStatus != OrderStatus.Completed && o.OrderStatus != OrderStatus.Cancelled).OrderBy(o => o.PickupFrom),
            };
            // A laundry that can't pay the fee for one more order sees no new ones. The app shows the wallet instead.
            if (view == "available" && !(await VendorWallet.State(_db, Options, UserId)).CanTakeOrders) return Ok(Array.Empty<object>());
            var viewer = view == "available" ? Viewer.Browsing : Viewer.AssignedServicer;
            var orders = await query.Take(100).ToListAsync();
            if (viewer != Viewer.Browsing) return Ok(orders.Select(o => OrderView.From(o, viewer)));
            // Show what the laundry would earn before it accepts.
            var margin = await MyMargin();
            var vendorFee = (await _db.CurrentSettings(Options)).VendorFee;
            return Ok(orders.Select(o =>
            {
                var view = OrderView.From(o, viewer);
                view["earnings"] = OrderMoney.Of(o.Amount + o.Discount, o.PlatformFee, o.DeliveryFee, margin, vendorFee).Earnings;
                return view;
            }));
        }

        /// <summary>
        /// A small answer the app asks for every few seconds while it is open, to show new orders as they come in.
        /// </summary>
        [HttpGet("new")]
        public async Task<IActionResult> New()
        {
            // Like the list: a laundry whose wallet can't pay one fee hears of no new orders.
            if (!(await VendorWallet.State(_db, Options, UserId)).CanTakeOrders) return Ok(new { count = 0, latest = Array.Empty<object>() });
            var available = Dashboards.Available(_db, UserId);
            var latest = await available.OrderByDescending(o => o.OrderedOn).Take(20)
                .Select(o => new { o.Id, o.OrderedOn, o.PickupNow, City = o.Address!.City, Pincode = o.Address.Pincode }).ToListAsync();
            return Ok(new
            {
                count = await available.CountAsync(),
                latest = latest.Select(o => new { id = o.Id, number = OrderView.Number(o.Id), area = $"{o.City} {o.Pincode}", pickupNow = o.PickupNow, orderedOn = o.OrderedOn }),
            });
        }

        [HttpGet("{id}")]
        public async Task<IActionResult> Get(Guid id)
        {
            var order = await _db.Orders.AsNoTracking().Include(o => o.Items).Include(o => o.Address).Include(o => o.User)
                .SingleOrDefaultAsync(o => o.Id == id && o.ServicerId == UserId);
            if (order == null) return NotFound(new { message = "Job not found." });
            return Ok(await OrderView.WithHistory(_db, order, Viewer.AssignedServicer));
        }

        [HttpPost("{id}/accept")]
        public async Task<IActionResult> Accept(Guid id)
        {
            var (result, wallet) = await OrderFlow.Accept(_db, Options, id, UserId, await MyMargin());
            if (result == AcceptResult.Accepted)
            {
                await _notify.OrderMoved(_db, id, OrderStatus.ForPickup, UserId);
                // The fee for this order emptied the wallet: say so before the next order is missed.
                var after = await VendorWallet.State(_db, Options, UserId);
                if (!after.CanTakeOrders) await _notify.WalletLow(_db, UserId, after.LowMessage);
            }
            return result switch
            {
                AcceptResult.Accepted => await Get(id),
                AcceptResult.WalletLow => Conflict(new { message = wallet!.LowMessage, code = "wallet-low" }),
                _ => Conflict(new { message = "This job has already been taken or cancelled." }),
            };
        }

        /// <summary>Only for orders sent to this laundry. Others simply stay available to the rest.</summary>
        [HttpPost("{id}/decline")]
        public async Task<IActionResult> Decline(Guid id)
        {
            if (!(await _db.Orders.AnyAsync(o => o.Id == id && o.ShopId == UserId && o.ServicerId == null)
                && await OrderFlow.Move(_db, id, OrderStatus.Confirmed, OrderStatus.Cancelled, UserId)))
                return Conflict(new { message = "This order can't be declined any more." });
            await _notify.OrderMoved(_db, id, OrderStatus.Cancelled, UserId);
            return NoContent();
        }

        /// <summary>Makes one tag per piece. Calling it again returns the same tags.</summary>
        [HttpPost("{id}/tags")]
        public async Task<IActionResult> MakeTags(Guid id)
        {
            var order = await _db.Orders.AsNoTracking().Include(o => o.Items).SingleOrDefaultAsync(o => o.Id == id && o.ServicerId == UserId);
            if (order == null) return NotFound(new { message = "Job not found." });
            if (order.OrderStatus is OrderStatus.Completed or OrderStatus.Cancelled) return Conflict(new { message = "This job is finished." });
            // A second tap at the same moment waits here, then finds the tags already made.
            await using var tx = await _db.Database.BeginTransactionAsync();
            await _db.Database.ExecuteSqlInterpolatedAsync($"SELECT 1 FROM Orders WITH (UPDLOCK, ROWLOCK) WHERE Id = {id}");
            if (!await _db.GarmentTags.AnyAsync(t => t.OrderId == id))
            {
                var pieces = order.Items.OrderBy(i => i.ItemName).SelectMany(i => Enumerable.Repeat(i.ItemName ?? i.ItemType, i.ItemCount));
                _db.GarmentTags.AddRange(pieces.Select((name, i) => new GarmentTag { Code = GarmentCode.New(), OrderId = id, Number = i + 1, ItemName = name }));
                await _db.SaveChangesAsync();
            }
            await tx.CommitAsync();
            return await Get(id);
        }

        [HttpPost("{id}/scan")]
        public async Task<IActionResult> ScanTag(Guid id, ScanTagRequest input)
        {
            var code = GarmentCode.Clean(input.Code);
            var status = await _db.Orders.Where(o => o.Id == id && o.ServicerId == UserId).Select(o => (OrderStatus?)o.OrderStatus).SingleOrDefaultAsync();
            if (status == null) return NotFound(new { message = "Job not found." });
            var now = DateTime.Now;
            var marked = await _db.GarmentTags.Where(t => t.Code == code && t.OrderId == id)
                .ExecuteUpdateAsync(s => s.SetProperty(t => t.ScannedStatus, status).SetProperty(t => t.ScannedAt, now));
            if (marked == 1) return await Get(id);
            var other = await TagOrder(code);
            return NotFound(new { message = other == null ? "This isn't one of your tags." : $"Wrong order: this piece belongs to {OrderView.Number(other.Value)}.", code = "wrong-tag" });
        }

        /// <summary>Finds the job a loose piece belongs to.</summary>
        [HttpGet("tag/{code}")]
        public async Task<IActionResult> ByTag(string code) =>
            await TagOrder(GarmentCode.Clean(code)) is Guid id ? await Get(id) : NotFound(new { message = "This isn't one of your tags." });

        private async Task<Guid?> TagOrder(string code) =>
            await (from t in _db.GarmentTags join o in _db.Orders on t.OrderId equals o.Id where t.Code == code && o.ServicerId == UserId select (Guid?)o.Id).SingleOrDefaultAsync();

        [HttpPost("{id}/advance")]
        public async Task<IActionResult> Advance(Guid id, AdvanceRequest input)
        {
            var order = await _db.Orders.AsNoTracking().Where(o => o.Id == id && o.ServicerId == UserId)
                .Select(o => new { o.DeliveryPin, o.AtCounter }).SingleOrDefaultAsync();
            if (order == null) return NotFound(new { message = "Job not found." });
            if (!Enum.TryParse<OrderStatus>(input.From, out var from) || !OrderFlow.Next.TryGetValue(from, out var to))
                return BadRequest(new { message = "This job has no next step." });
            if (order.AtCounter && from == OrderStatus.Ready) to = OrderStatus.Completed; // collected at the shop
            if (to == OrderStatus.Completed && order.DeliveryPin != null && order.DeliveryPin != input.Pin)
                return BadRequest(new { message = "Wrong delivery PIN. Ask the customer for the PIN in their app." });
            // Every piece carries a QR tag before it goes in the wash, so nothing gets lost or mixed up. Not skippable.
            if (to == OrderStatus.Washing && !await _db.GarmentTags.AnyAsync(t => t.OrderId == id))
                return Conflict(new { message = "Make the QR tags and put one on each piece before cleaning.", code = "tags-needed" });
            if (from != OrderStatus.ForPickup && !input.SkipScan)
            {
                var missing = await _db.GarmentTags.Where(t => t.OrderId == id && t.ScannedStatus != from).OrderBy(t => t.Number).ToListAsync();
                if (missing.Count > 0)
                    return Conflict(new { message = "Not scanned yet: " + string.Join(", ", missing.Select(t => $"{t.Number}. {t.ItemName}")), code = "pieces-missing" });
            }
            if (!await OrderFlow.Move(_db, id, from, to, UserId, input.Donated)) return Conflict(new { message = "This job has changed. Refresh and try again." });
            await _notify.OrderMoved(_db, id, to, UserId);
            return await Get(id);
        }

        /// <summary>The rider sets off to pick up: the customer is told and can follow on the map.</summary>
        [HttpPost("{id}/on-the-way")]
        public async Task<IActionResult> OnTheWay(Guid id, LocationRequest? input)
        {
            var order = await _db.Orders.AsNoTracking().Where(o => o.Id == id && o.ServicerId == UserId)
                .Select(o => new { o.OrderStatus, o.AtCounter, Customer = o.User.Id, o.ShopName }).SingleOrDefaultAsync();
            if (order == null) return NotFound(new { message = "Job not found." });
            if (order.OrderStatus != OrderStatus.ForPickup || order.AtCounter) return Conflict(new { message = "This job isn't waiting for a pickup." });
            if (await Tracking.Start(_db, id, "pickup", input))
                await _notify.RiderOnTheWay(_db, order.Customer, id, order.ShopName);
            return await Get(id);
        }

        /// <summary>
        /// The rider's phone sends its place every few seconds while a pickup or delivery trip is under way.
        /// It is refused at any other time, so the laundry's place is never shared outside a trip.
        /// </summary>
        [HttpPost("{id}/location")]
        public async Task<IActionResult> Location(Guid id, LocationRequest input)
        {
            var status = await _db.Orders.Where(o => o.Id == id && o.ServicerId == UserId && !o.AtCounter).Select(o => (OrderStatus?)o.OrderStatus).SingleOrDefaultAsync();
            var leg = Tracking.LegOf(status);
            if (leg == null) return Conflict(new { message = "Location is shared only during a pickup or delivery trip.", code = "not-on-trip" });
            await Tracking.Save(_db, id, leg, input);
            return NoContent();
        }
    }

    /// <summary>What the QR labels contain. Also printed as text, without characters that look alike.</summary>
    public static class GarmentCode
    {
        private const string Letters = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
        public static string New() => new(Enumerable.Range(0, 8).Select(_ => Letters[RandomNumberGenerator.GetInt32(Letters.Length)]).ToArray());
        public static string Clean(string code) => code.Trim().Replace(" ", "").Replace("-", "").ToUpperInvariant();
    }
}
