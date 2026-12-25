using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    public class AddressRequest
    {
        [StringLength(30)] public string? Label { get; set; }
        [Required, StringLength(200)] public string Street { get; set; } = "";
        [StringLength(100)] public string? Landmark { get; set; }
        [Required, StringLength(60)] public string City { get; set; } = "";
        [Required, StringLength(60)] public string State { get; set; } = "";
        [Required, RegularExpression(@"^[0-9]{5,6}$", ErrorMessage = "Enter a valid PIN code.")] public string Pincode { get; set; } = "";
        [Required, RegularExpression(@"^\+?[0-9 ]{10,15}$", ErrorMessage = "Enter a valid phone number.")] public string ContactPhone { get; set; } = "";
    }

    public class OrderLine
    {
        public Guid PriceId { get; set; }
        [Range(1, 99)] public int Count { get; set; }
        [StringLength(200)] public string? Note { get; set; }
        /// <summary>A photo of the item the customer uploaded first (POST api/mobile/photos). Lines may share one.</summary>
        public Guid? PhotoId { get; set; }
    }

    public class PlaceOrderRequest
    {
        /// <summary>Made by the app, so that a retry after a lost connection can't place the order twice.</summary>
        public Guid Id { get; set; }
        [Required, MinLength(1), MaxLength(100)] public List<OrderLine> Lines { get; set; } = new();
        /// <summary>The laundry the customer chose.</summary>
        [Required] public string ShopId { get; set; } = "";
        public Guid AddressId { get; set; }
        public DateTime PickupFrom { get; set; }
        /// <summary>Pick up as soon as possible. PickupFrom is then ignored.</summary>
        public bool PickupNow { get; set; }
        public DateTime DeliveryFrom { get; set; }
        [MaxLength(10)] public List<string> Preferences { get; set; } = new();
        [StringLength(500)] public string? Instructions { get; set; }
        /// <summary>The total the customer saw. The order is refused if the real one differs.</summary>
        public double? ExpectedTotal { get; set; }
        /// <summary>Pay part of it with coins, as much as the rules allow.</summary>
        public bool UseCoins { get; set; }
        /// <summary>Pay online through Razorpay instead of cash on delivery.</summary>
        public bool PayOnline { get; set; }
        /// <summary>Old clothes to give away, collected with this pickup.</summary>
        [Range(0, Donations.MostPieces, ErrorMessage = "You can donate up to 30 pieces with one pickup.")] public int DonatePieces { get; set; }
    }

    public record Slot(DateTime From, DateTime To);

    [ApiController, Route("api/mobile"), MobileAuthorize]
    public class MobileCustomerController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly MobileOptions _options;

        public MobileCustomerController(ApplicationDbContext db, IOptions<MobileOptions> options)
        {
            _db = db; _options = options.Value;
        }

        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier);

        [HttpGet("shops")]
        public async Task<IActionResult> ShopList(string? search = null, string? service = null, double? minRating = null, string? sort = null,
            [Range(-90, 90)] double? lat = null, [Range(-180, 180)] double? lng = null) =>
            Ok(await ShopFinder.Find(_db, search, service, minRating, sort, lat, lng));

        [HttpGet("catalog")]
        public async Task<IActionResult> Catalog(string shop)
        {
            var s = await Shops.Find(_db, shop, UserId);
            if (s == null) return NotFound(new { message = "This laundry isn't taking orders right now. Choose another.", code = "shop-closed" });
            var fees = await _db.CurrentSettings(_options);
            return Ok(new
            {
                shop = new { id = s.LaundryId, s.Name, s.About, s.Area, s.Phone, logo = Shops.LogoUrl(s.LaundryId, s.LogoVersion) },
                items = await Shops.Items(_db, shop).Where(i => i.IsActive).Select(i => new { i.Id, i.Name, i.Category, i.Price, i.Service }).ToListAsync(),
                preferences = OrderPlacement.AllowedPreferences,
                platformFee = fees.PlatformFee,
                deliveryFee = fees.DeliveryFee,
                turnaroundHours = _options.TurnaroundHours,
            });
        }

        [HttpPost("scan"), RequestSizeLimit(9_000_000)]
        public async Task<IActionResult> Scan(IFormFile photo, [FromForm, Required] string shop, [FromForm, Required] string service, [FromServices] IClothesDetector detector,
            [FromServices] IMemoryCache cache, [FromServices] IOptions<DetectionOptions> detection, CancellationToken ct)
        {
            using var ms = new MemoryStream();
            await photo.CopyToAsync(ms, ct);
            var bytes = ms.ToArray();
            var type = Photo.TypeOf(bytes);
            if (type == null || bytes.Length > 8_000_000) return BadRequest(new { message = "Send a JPEG, PNG or WebP photo under 8 MB." });
            if (!(await _db.CurrentSettings(_options)).PhotoScan)
                return Conflict(new { message = "Scanning photos is turned off. Pick your clothes from the price list.", code = "scan-off" });

            if (await Shops.Find(_db, shop, UserId) == null) return NotFound(new { message = "This laundry isn't taking orders right now. Choose another." });
            var catalog = await Shops.Items(_db, shop).Where(i => i.IsActive && i.Service == service)
                .Select(i => new CatalogItem(i.Id, i.Name, i.Category, i.Price)).ToListAsync();
            if (catalog.Count == 0) return BadRequest(new { message = "This laundry no longer offers that service." });

            // Every scan can cost money, so one account can't run them without limit.
            var counter = cache.GetOrCreate($"scans:{UserId}:{DateTime.UtcNow:yyyyMMddHH}", e =>
            {
                e.AbsoluteExpirationRelativeToNow = TimeSpan.FromHours(1);
                return new int[1];
            })!;
            if (Interlocked.Increment(ref counter[0]) > detection.Value.ScansPerHour)
                return StatusCode(429, new { message = "You've reached the scan limit for this hour. You can still add items by hand." });

            try
            {
                // The photo is only held in memory for this request and is never saved.
                var found = await detector.Detect(bytes, type, catalog, ct);
                return Ok(new
                {
                    items = found.Items.Select(i => new { priceId = i.Id, i.Count, i.Confidence, i.Seen }),
                    found.Unmatched,
                    found.Demo,
                });
            }
            catch (DetectionException e)
            {
                return StatusCode(503, new { message = e.Message });
            }
        }

        /// <summary>
        /// A photo of clothes for an order the customer is about to place. It is kept with the order, so the laundry's count
        /// and the clothes' state can be checked against it; a photo no order names is seen by nobody.
        /// </summary>
        [HttpPost("photos"), RequestSizeLimit(OrderPhotos.MostBytes + 500_000)]
        public async Task<IActionResult> AddItemPhoto(IFormFile photo)
        {
            if (await _db.ItemPhotos.CountAsync(p => p.UserId == UserId && p.OrderId == null && p.At > DateTime.UtcNow.AddDays(-1)) >= OrderPhotos.MostWaiting)
                return StatusCode(429, new { message = "Too many photos without an order today. Place your order, or try again tomorrow." });
            using var ms = new MemoryStream();
            await photo.CopyToAsync(ms);
            var bytes = ms.ToArray();
            var type = Photo.TypeOf(bytes);
            if (type == null || bytes.Length > OrderPhotos.MostBytes) return BadRequest(new { message = "Send a JPEG, PNG or WebP photo under 4 MB." });
            var p = new ItemPhoto { Id = Guid.NewGuid(), UserId = UserId, Data = bytes, ContentType = type, At = DateTime.UtcNow };
            _db.ItemPhotos.Add(p);
            await _db.SaveChangesAsync();
            return Ok(new { id = p.Id });
        }

        /// <summary>An order's photo, for the customer, the laundry it went to and admins.</summary>
        [HttpGet("orders/{id:guid}/photos/{photoId:guid}")]
        public async Task<IActionResult> GetItemPhoto(Guid id, Guid photoId)
        {
            var o = await _db.Orders.AsNoTracking().Where(o => o.Id == id).Select(o => new { CustomerId = o.User.Id, o.ShopId, o.ServicerId }).SingleOrDefaultAsync();
            if (o == null || (o.CustomerId != UserId && o.ShopId != UserId && o.ServicerId != UserId && !User.IsInRole("Admin"))) return NotFound();
            var p = await _db.ItemPhotos.AsNoTracking().Where(p => p.Id == photoId && p.OrderId == id).Select(p => new { p.Data, p.ContentType }).SingleOrDefaultAsync();
            if (p == null) return NotFound();
            Response.Headers.CacheControl = "private, max-age=86400";
            return File(p.Data, p.ContentType);
        }

        /// <summary>The tag of a piece cleaned before, as an item of this shop. Only for the customer or laundry of that earlier order.</summary>
        [HttpGet("scan/tag/{code}")]
        public async Task<IActionResult> ScanTag(string code, string shop)
        {
            if (await Shops.Find(_db, shop, UserId) == null) return NotFound(new { message = "This laundry isn't taking orders right now. Choose another." });
            var clean = GarmentCode.Clean(code);
            var name = await (from t in _db.GarmentTags join o in _db.Orders on t.OrderId equals o.Id
                              where t.Code == clean && (o.ServicerId == UserId || o.User.Id == UserId) select t.ItemName).SingleOrDefaultAsync();
            if (name == null) return NotFound(new { message = "This isn't one of your tags." });
            // Orders keep the item's name, so the same name in two categories leaves the choice to the user.
            var items = (await Shops.Items(_db, shop).Where(i => i.IsActive).ToListAsync())
                .Where(i => string.Equals(OrderPlacement.OrderName(i), name, StringComparison.OrdinalIgnoreCase)).ToList();
            if (items.Count == 0) return NotFound(new { message = $"{name} isn't on this laundry's price list. Add it by hand." });
            return Ok(new { priceId = items[0].Id, name, unsure = items.Count > 1 });
        }

        [HttpGet("addresses")]
        public async Task<IActionResult> Addresses() =>
            Ok(await OrderPlacement.Addresses(_db, UserId));

        [HttpPost("addresses")]
        public async Task<IActionResult> AddAddress(AddressRequest input)
        {
            return Ok(await OrderPlacement.AddAddress(_db, UserId, input));
        }

        /// <summary>Changes an address. Past orders keep pointing at the old one, so it is archived and the edit saved as new.</summary>
        [HttpPost("addresses/{id}")]
        public async Task<IActionResult> EditAddress(Guid id, AddressRequest input)
        {
            var address = await _db.Address.SingleOrDefaultAsync(a => a.Id == id && a.User.Id == UserId && !a.IsArchived);
            if (address == null) return NotFound(new { message = "This address was removed." });
            address.IsArchived = true;
            return Ok(await OrderPlacement.AddAddress(_db, UserId, input));
        }

        [HttpDelete("addresses/{id}")]
        public async Task<IActionResult> RemoveAddress(Guid id)
        {
            var address = await _db.Address.SingleOrDefaultAsync(a => a.Id == id && a.User.Id == UserId);
            if (address == null) return NotFound();
            address.IsArchived = true; // past orders still point at it
            await _db.SaveChangesAsync();
            return NoContent();
        }

        [HttpGet("slots")]
        public IActionResult Slots() => Ok(new
        {
            pickup = OrderPlacement.PickupSlots(),
            delivery = OrderPlacement.DeliverySlots(_options),
            now = OrderPlacement.BookNow(_options),
            nowHours = new { from = _options.BookNowFromHour, until = _options.BookNowUntilHour, minutes = _options.BookNowMinutes },
        });

        [HttpPost("orders")]
        public async Task<IActionResult> PlaceOrder(PlaceOrderRequest input, [FromServices] NewOrderAlerts alerts)
        {
            var placed = await OrderPlacement.Place(_db, _options, input, UserId, UserId);
            // An order paid online alerts the laundries once it is paid.
            if (placed.Error == null && placed.Created && !input.PayOnline) alerts.Queue(input.Id);
            return placed.Error == null ? await Order(input.Id) : StatusCode(placed.Status, new { message = placed.Error, code = placed.Code });
        }

        [HttpGet("orders")]
        public async Task<IActionResult> Orders()
        {
            var orders = await _db.Orders.AsNoTracking().Include(o => o.Items).Include(o => o.Address).Include(o => o.User)
                .Where(o => o.User.Id == UserId).OrderByDescending(o => o.OrderedOn).Take(50).ToListAsync();
            return Ok(orders.Select(o => OrderView.From(o, Viewer.Customer)));
        }

        [HttpGet("orders/{id}")]
        public async Task<IActionResult> Order(Guid id)
        {
            var order = await _db.Orders.AsNoTracking().Include(o => o.Items).Include(o => o.Address).Include(o => o.User)
                .SingleOrDefaultAsync(o => o.Id == id && o.User.Id == UserId);
            if (order == null) return NotFound(new { message = "Order not found." });
            return Ok(await OrderView.WithHistory(_db, order, Viewer.Customer));
        }

        [HttpPost("orders/{id}/cancel")]
        public async Task<IActionResult> Cancel(Guid id, [FromServices] Notifier notify)
        {
            // Orders already paid online need a refund, so they can't be cancelled here.
            var method = await _db.Orders.Where(o => o.Id == id && o.User.Id == UserId).Select(o => new { o.PaymentMethod }).SingleOrDefaultAsync();
            if (method?.PaymentMethod == null)
                return NotFound(new { message = "This order can't be cancelled in the app." });
            var froms = method.PaymentMethod == AppPayments.Online ? AppPayments.Unpaid : new[] { OrderStatus.Confirmed, OrderStatus.ForPickup };
            foreach (var from in froms)
                if (await OrderFlow.Move(_db, id, from, OrderStatus.Cancelled, UserId))
                {
                    await notify.OrderMoved(_db, id, OrderStatus.Cancelled, UserId);
                    return await Order(id);
                }
            return Conflict(new { message = "This order has already been picked up, so it can't be cancelled." });
        }

        /// <summary>Live tracking: the stage, the rider's place during a trip, and a rough arrival time.</summary>
        [HttpGet("orders/{id}/track")]
        public async Task<IActionResult> Track(Guid id)
        {
            var order = await _db.Orders.AsNoTracking().Where(o => o.Id == id && o.User.Id == UserId)
                .Select(o => new Tracking.TrackFacts(o.Id, o.OrderStatus, o.AtCounter, o.ServicerId, o.PickupFrom, o.PickupTo, o.DeliveryFrom, o.DeliveryTo))
                .SingleOrDefaultAsync();
            if (order == null) return NotFound(new { message = "Order not found." });
            return Ok(await Tracking.View(_db, order));
        }

        /// <summary>The customer drops a pin where they are, so the rider finds them and the arrival time is closer.</summary>
        [HttpPost("orders/{id}/pin")]
        public async Task<IActionResult> Pin(Guid id, LocationRequest input)
        {
            var status = await _db.Orders.Where(o => o.Id == id && o.User.Id == UserId).Select(o => (OrderStatus?)o.OrderStatus).SingleOrDefaultAsync();
            if (status == null) return NotFound(new { message = "Order not found." });
            if (status is OrderStatus.Completed or OrderStatus.Cancelled) return Conflict(new { message = "This order is finished." });
            await Tracking.Pin(_db, id, input);
            return await Track(id);
        }

    }
}
