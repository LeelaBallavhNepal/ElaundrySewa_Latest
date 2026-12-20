using ELaundry.Web.Data;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Identity.UI.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;

namespace ELaundry.Web.Mobile
{
    /// <summary>Base for everything only an approved laundry may do.</summary>
    [ApiController, MobileAuthorize(Roles = "Provider,Rider")]
    public abstract class LaundryController : ControllerBase, IAsyncActionFilter
    {
        protected readonly ApplicationDbContext Db;
        protected readonly MobileOptions Options;
        protected LaundryController(ApplicationDbContext db, IOptions<MobileOptions> options) { Db = db; Options = options.Value; }

        protected string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        [NonAction]
        public async Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
        {
            if (await Db.Users.AnyAsync(u => u.Id == UserId && u.IsActive)) await next();
            else context.Result = StatusCode(403, new { message = "Your servicer account is waiting for approval." });
        }

        protected async Task<double> MyMargin() =>
            await Db.Users.Where(u => u.Id == UserId).Select(u => u.MarginPercent).SingleAsync()
            ?? (await Db.CurrentSettings(Options)).MarginPercent;
    }

    public class ShopRequest
    {
        [Required, StringLength(80)] public string Name { get; set; } = "";
        [StringLength(300)] public string? About { get; set; }
        [StringLength(120)] public string? Area { get; set; }
        [RegularExpression(@"^\+?[0-9 ]{10,15}$", ErrorMessage = "Enter a valid phone number.")] public string? Phone { get; set; }
        [Required] public bool? Open { get; set; }
        /// <summary>Where the phone is now. Leaving them out keeps the saved place.</summary>
        [Range(-90, 90)] public double? Latitude { get; set; }
        [Range(-180, 180)] public double? Longitude { get; set; }
    }

    public class ShopItemRequest
    {
        [Required, StringLength(40)] public string Service { get; set; } = "";
        [Required, StringLength(40)] public string Category { get; set; } = "";
        [Required, StringLength(80)] public string Name { get; set; } = "";
        [Required, Range(1, 100000, ErrorMessage = "Enter a price from 1 to 100000.")] public double? Price { get; set; }
        public bool Active { get; set; } = true;
    }

    public class PriceListItem
    {
        [Required, StringLength(40)] public string Category { get; set; } = "";
        [Required, StringLength(80)] public string Name { get; set; } = "";
        [Required, Range(1, 100000, ErrorMessage = "Enter a price from 1 to 100000.")] public double? Price { get; set; }
    }

    /// <summary>Prices the laundry checked after reading them from a photo.</summary>
    public class PriceListRequest
    {
        [Required, StringLength(40)] public string Service { get; set; } = "";
        [Required, MinLength(1), MaxLength(100)] public List<PriceListItem> Items { get; set; } = new();
    }

    /// <summary>Renames or removes a whole service, or one category inside it.</summary>
    public class ShopGroupRequest
    {
        [Required, StringLength(40)] public string Service { get; set; } = "";
        /// <summary>Null means the whole service.</summary>
        [StringLength(40)] public string? Category { get; set; }
        /// <summary>Null removes the group with everything in it.</summary>
        [StringLength(40)] public string? NewName { get; set; }
    }

    public class CounterOrderRequest
    {
        public Guid Id { get; set; }
        /// <summary>From the lookup. Null creates a customer from the fields below.</summary>
        public string? CustomerId { get; set; }
        [StringLength(60)] public string? FirstName { get; set; }
        [StringLength(60)] public string? LastName { get; set; }
        [EmailAddress, StringLength(256)] public string? Email { get; set; }
        [StringLength(20)] public string? Phone { get; set; }
        [Required, MinLength(1), MaxLength(100)] public List<OrderLine> Lines { get; set; } = new();
        public DateTime ReadyFrom { get; set; }
        [MaxLength(10)] public List<string> Preferences { get; set; } = new();
        [StringLength(500)] public string? Instructions { get; set; }
        public double? ExpectedTotal { get; set; }
    }

    [Route("api/mobile/shop")]
    public class MobileShopController : LaundryController
    {
        private const int MaxItems = 500;
        public MobileShopController(ApplicationDbContext db, IOptions<MobileOptions> options) : base(db, options) { }

        [HttpGet]
        public async Task<IActionResult> Mine()
        {
            var s = await Shops.OwnShop(Db, UserId);
            return Ok(new
            {
                id = s.LaundryId, s.Name, s.About, s.Area, s.Phone, open = s.IsOpen, located = s.Latitude != null, logo = Shops.LogoUrl(s.LaundryId, s.LogoVersion),
                items = await Shops.Items(Db, UserId).Select(i => new { i.Id, i.Service, i.Category, i.Name, i.Price, active = i.IsActive }).ToListAsync(),
            });
        }

        [HttpPost]
        public async Task<IActionResult> Save(ShopRequest input)
        {
            var s = await Shops.OwnShop(Db, UserId);
            s.Name = input.Name.Trim();
            s.About = Text(input.About);
            s.Area = Text(input.Area);
            s.Phone = Text(input.Phone);
            s.IsOpen = input.Open!.Value;
            if (input.Latitude != null && input.Longitude != null) (s.Latitude, s.Longitude) = (input.Latitude, input.Longitude);
            await Db.SaveChangesAsync();
            return await Mine();
        }

        private static string? Text(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();

        [HttpPost("logo"), RequestSizeLimit(2_500_000)]
        public async Task<IActionResult> SaveLogo(IFormFile logo)
        {
            using var ms = new MemoryStream();
            await logo.CopyToAsync(ms);
            var bytes = ms.ToArray();
            var type = Photo.TypeOf(bytes);
            if (type == null || bytes.Length > 2_000_000) return BadRequest(new { message = "Choose a JPEG, PNG or WebP picture under 2 MB." });
            var s = await Shops.OwnShop(Db, UserId);
            (s.Logo, s.LogoType, s.LogoVersion) = (bytes, type, Guid.NewGuid());
            await Db.SaveChangesAsync();
            return await Mine();
        }

        [HttpDelete("logo")]
        public async Task<IActionResult> RemoveLogo()
        {
            var s = await Shops.OwnShop(Db, UserId);
            (s.Logo, s.LogoType, s.LogoVersion) = (null, null, null);
            await Db.SaveChangesAsync();
            return await Mine();
        }

        [HttpPost("items")]
        public Task<IActionResult> AddItem(ShopItemRequest input) => SaveItem(null, input);

        [HttpPost("items/{id}")]
        public Task<IActionResult> ChangeItem(Guid id, ShopItemRequest input) => SaveItem(id, input);

        private async Task<IActionResult> SaveItem(Guid? id, ShopItemRequest input)
        {
            await Shops.OwnShop(Db, UserId);
            var (service, category, name) = (input.Service.Trim(), input.Category.Trim(), input.Name.Trim());
            if (service == "" || category == "" || name == "") return BadRequest(new { message = "Enter a service, category and name." });
            if (await Db.ShopItems.AnyAsync(i => i.LaundryId == UserId && i.Id != id && i.Service == service && i.Category == category && i.Name == name))
                return Conflict(new { message = $"{name} is already in {category}." });
            ShopItem? item;
            if (id == null)
            {
                if (await Db.ShopItems.CountAsync(i => i.LaundryId == UserId) >= MaxItems) return BadRequest(new { message = $"A shop can have up to {MaxItems} items." });
                Db.ShopItems.Add(item = new ShopItem { Id = Guid.NewGuid(), LaundryId = UserId });
            }
            else
            {
                item = await Db.ShopItems.SingleOrDefaultAsync(i => i.Id == id && i.LaundryId == UserId);
                if (item == null) return NotFound(new { message = "This item was deleted." });
            }
            (item.Service, item.Category, item.Name, item.Price, item.IsActive) = (service, category, name, Math.Round(input.Price!.Value, 2), input.Active);
            await Db.SaveChangesAsync();
            return await Mine();
        }

        /// <summary>
        /// Reads items and prices from a photo of a price list or of clothes. Nothing is saved:
        /// the laundry checks the result, then sends it to items/bulk.
        /// </summary>
        [HttpPost("items/scan"), RequestSizeLimit(9_000_000)]
        public async Task<IActionResult> ScanPrices(IFormFile photo, [FromForm, Required, StringLength(40)] string service, [FromServices] IPriceListReader reader,
            [FromServices] IMemoryCache cache, [FromServices] IOptions<DetectionOptions> detection, CancellationToken ct)
        {
            using var ms = new MemoryStream();
            await photo.CopyToAsync(ms, ct);
            var bytes = ms.ToArray();
            var type = Photo.TypeOf(bytes);
            if (type == null || bytes.Length > 8_000_000) return BadRequest(new { message = "Send a JPEG, PNG or WebP photo under 8 MB." });

            // Every reading can cost money, so it shares the hourly limit with clothes scans.
            var counter = cache.GetOrCreate($"scans:{UserId}:{DateTime.UtcNow:yyyyMMddHH}", e =>
            {
                e.AbsoluteExpirationRelativeToNow = TimeSpan.FromHours(1);
                return new int[1];
            })!;
            if (Interlocked.Increment(ref counter[0]) > detection.Value.ScansPerHour)
                return StatusCode(429, new { message = "You've reached the photo limit for this hour. You can still add items by hand." });

            await Shops.OwnShop(Db, UserId);
            service = service.Trim();
            var mine = await Db.ShopItems.AsNoTracking().Where(i => i.LaundryId == UserId).ToListAsync(ct);
            var categories = mine.Where(i => i.Service == service).Select(i => i.Category).Distinct().ToList();
            try
            {
                // The photo is only held in memory for this request and is never saved.
                var read = await reader.Read(bytes, type, categories, ct);
                return Ok(new
                {
                    items = read.Items.Select(i =>
                    {
                        var match = PriceMatch.Find(mine, service, i.Name, i.Category);
                        return new { i.Name, i.Category, i.Price, i.Confidence, matchId = match?.Id, currentPrice = match?.Price, currentCategory = match?.Category };
                    }),
                    read.Demo,
                });
            }
            catch (DetectionException e)
            {
                return StatusCode(503, new { message = e.Message });
            }
        }

        /// <summary>Saves checked prices: an item already on the list gets the new price, any other item is added.</summary>
        [HttpPost("items/bulk")]
        public async Task<IActionResult> SavePrices(PriceListRequest input)
        {
            await Shops.OwnShop(Db, UserId);
            var service = input.Service.Trim();
            if (service == "") return BadRequest(new { message = "Choose a service." });
            var mine = await Db.ShopItems.Where(i => i.LaundryId == UserId).ToListAsync();
            var lines = input.Items
                .Select(i => (name: i.Name.Trim(), category: i.Category.Trim(), price: Math.Round(i.Price!.Value, 2)))
                .Where(i => i.name != "" && i.category != "")
                .DistinctBy(i => (i.name.ToLowerInvariant(), i.category.ToLowerInvariant()))
                .ToList();
            var added = lines.Count(l => PriceMatch.Find(mine, service, l.name, l.category) == null);
            if (mine.Count + added > MaxItems) return BadRequest(new { message = $"A shop can have up to {MaxItems} items." });
            foreach (var (name, category, price) in lines)
            {
                var item = PriceMatch.Find(mine, service, name, category);
                if (item == null)
                {
                    item = new ShopItem { Id = Guid.NewGuid(), LaundryId = UserId, Service = service, Category = category, Name = name };
                    Db.ShopItems.Add(item);
                    mine.Add(item);
                }
                (item.Price, item.IsActive) = (price, true);
            }
            await Db.SaveChangesAsync();
            return await Mine();
        }

        [HttpDelete("items/{id}")]
        public async Task<IActionResult> RemoveItem(Guid id)
        {
            await Db.ShopItems.Where(i => i.Id == id && i.LaundryId == UserId).ExecuteDeleteAsync();
            return await Mine();
        }

        [HttpPost("groups")]
        public async Task<IActionResult> ChangeGroup(ShopGroupRequest input)
        {
            var group = Db.ShopItems.Where(i => i.LaundryId == UserId && i.Service == input.Service && (input.Category == null || i.Category == input.Category));
            if (input.NewName == null)
            {
                await group.ExecuteDeleteAsync();
                return await Mine();
            }
            var name = input.NewName.Trim();
            if (name == "") return BadRequest(new { message = "Enter a name." });
            // Merging two groups could leave the same item in there twice, with two prices.
            var exists = await Db.ShopItems.Where(i => i.LaundryId == UserId && (input.Category == null ? i.Service == name : i.Service == input.Service && i.Category == name))
                .Select(i => input.Category == null ? i.Service : i.Category).FirstOrDefaultAsync();
            var current = input.Category ?? input.Service;
            if (exists != null && !string.Equals(exists, current, StringComparison.OrdinalIgnoreCase)) return Conflict(new { message = $"You already have {exists}." });
            if (input.Category == null) await group.ExecuteUpdateAsync(s => s.SetProperty(i => i.Service, name));
            else await group.ExecuteUpdateAsync(s => s.SetProperty(i => i.Category, name));
            return await Mine();
        }
    }

    public static class PriceMatch
    {
        /// <summary>
        /// The item of this service with the same name, ignoring case. When the name is in several categories, the one in
        /// <paramref name="category"/>; when none of them is, no match, so a new item is made in that category.
        /// </summary>
        public static ShopItem? Find(IEnumerable<ShopItem> items, string service, string name, string category)
        {
            var same = items.Where(i => i.Service == service && string.Equals(i.Name.Trim(), name.Trim(), StringComparison.OrdinalIgnoreCase)).ToList();
            return same.Count == 1 ? same[0] : same.FirstOrDefault(i => string.Equals(i.Category, category.Trim(), StringComparison.OrdinalIgnoreCase));
        }
    }

    /// <summary>Logos are public: they are shown to anyone choosing a laundry.</summary>
    [ApiController, Route("api/mobile/shops/{id}/logo")]
    public class MobileShopLogoController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobileShopLogoController(ApplicationDbContext db) { _db = db; }

        [HttpGet]
        public async Task<IActionResult> Logo(string id)
        {
            var logo = await _db.Shops.Where(s => s.LaundryId == id && s.Logo != null).Select(s => new { s.Logo, s.LogoType }).SingleOrDefaultAsync();
            if (logo == null) return NotFound();
            Response.Headers["X-Content-Type-Options"] = "nosniff";
            Response.Headers["Cache-Control"] = "public, max-age=31536000"; // the address changes with the logo
            return File(logo.Logo!, logo.LogoType!);
        }
    }

    /// <summary>Orders a laundry takes at its counter, for a customer known by email or phone number.</summary>
    [Route("api/mobile/shop")]
    public class MobileCounterController : LaundryController
    {
        private readonly UserManager<ApplicationUser> _users;
        private readonly IEmailSender _email;
        private readonly ILogger<MobileCounterController> _logger;

        public MobileCounterController(ApplicationDbContext db, IOptions<MobileOptions> options, UserManager<ApplicationUser> users,
            IEmailSender email, ILogger<MobileCounterController> logger) : base(db, options)
        {
            _users = users; _email = email; _logger = logger;
        }

        /// <summary>Only an exact email or phone number finds someone, and only enough is shown to ask "is this you?".</summary>
        [HttpGet("customers")]
        public async Task<IActionResult> Find([Required] string contact)
        {
            contact = contact.Trim();
            var phone = Contact.Phone(contact);
            if (phone == null && !new EmailAddressAttribute().IsValid(contact)) return BadRequest(new { message = "Enter an email address or a phone number." });
            return Ok((await Matching(phone == null ? contact : null, phone)).Select(u => new { u.Id, name = $"{u.FirstName} {(u.LastName.Length > 0 ? u.LastName[..1] : "")}".Trim() }));
        }

        private async Task<List<ApplicationUser>> Matching(string? email, string? phone)
        {
            var query = ClientList.Query(Db, laundry: false);
            if (email != null)
            {
                var normal = _users.NormalizeEmail(email);
                query = query.Where(u => u.NormalizedEmail == normal);
            }
            // Stored numbers may contain spaces or a country code. Several people can share a phone.
            else query = query.Where(u => u.PhoneNumber.Replace(" ", "").EndsWith(phone!));
            return (await query.Take(10).ToListAsync()).Where(u => !ClientAccess.IsBlocked(u)).ToList();
        }

        [HttpGet("slots")]
        public IActionResult Slots() => Ok(OrderPlacement.ReadySlots());

        [HttpPost("orders")]
        public async Task<IActionResult> Create(CounterOrderRequest input)
        {
            // One transaction: a refused order must not leave a half-registered customer behind.
            await using var tx = await Db.Database.BeginTransactionAsync();
            var done = await Db.Orders.AsNoTracking().Where(o => o.Id == input.Id).Select(o => new { o.ShopId }).SingleOrDefaultAsync();
            if (done != null) // sent again after a lost connection: don't email twice
                return done.ShopId == UserId ? await Invoice(input.Id) : Conflict(new { message = "Please try again." });

            string customerId;
            if (input.CustomerId != null)
            {
                var customer = await ClientList.Query(Db, laundry: false).SingleOrDefaultAsync(u => u.Id == input.CustomerId);
                if (customer == null || ClientAccess.IsBlocked(customer)) return NotFound(new { message = "This customer was not found or is blocked." });
                customerId = customer.Id;
            }
            else
            {
                var (created, problem) = await Register(input);
                if (created == null) return problem!;
                customerId = created.Id;
            }

            var placed = await OrderPlacement.PlaceAtCounter(Db, Options, input, customerId, UserId, await MyMargin());
            if (placed.Error != null) return StatusCode(placed.Status, new { message = placed.Error, code = placed.Code });
            await tx.CommitAsync();

            var order = await Load(input.Id);
            var emailed = await (await InvoiceFor(order!, forCustomer: true)).Email(_email, _logger);
            return await Invoice(input.Id, emailed);
        }

        private async Task<(ApplicationUser?, IActionResult?)> Register(CounterOrderRequest input)
        {
            var email = string.IsNullOrWhiteSpace(input.Email) ? null : input.Email.Trim();
            var phone = Contact.Phone(input.Phone);
            if (string.IsNullOrWhiteSpace(input.FirstName)) return (null, BadRequest(new { message = "Enter the customer's name." }));
            if (phone == null && !string.IsNullOrWhiteSpace(input.Phone)) return (null, BadRequest(new { message = "Enter a valid phone number." }));
            if (email == null && phone == null) return (null, BadRequest(new { message = "Enter an email address or a phone number." }));
            if (email != null && await _users.FindByEmailAsync(email) != null) return (null, Conflict(new { message = "This email already has an account." }));
            if (email == null && (await _users.FindByNameAsync(phone!) != null || (await Matching(null, phone)).Count > 0))
                return (null, Conflict(new { message = "This phone number already has an account." }));
            var user = new ApplicationUser
            {
                FirstName = input.FirstName.Trim(), LastName = input.LastName?.Trim() ?? "", Email = email, UserName = email ?? phone,
                PhoneNumber = phone, IsActive = true, InvitedById = UserId,
            };
            var result = await _users.CreateAsync(user); // no password: the customer creates it from the link
            return result.Succeeded ? (user, null) : (null, BadRequest(new { message = string.Join(" ", result.Errors.Select(e => e.Description)) }));
        }

        /// <summary>The invoice as a message to share again, with a fresh password link if the customer still needs one.</summary>
        [HttpGet("orders/{id}/invoice")]
        public Task<IActionResult> Invoice(Guid id) => Invoice(id, null);

        private async Task<IActionResult> Invoice(Guid id, bool? emailed)
        {
            var order = await Load(id);
            if (order == null) return NotFound(new { message = "Order not found." });
            return Ok(new
            {
                orderId = order.Id, number = OrderView.Number(order.Id), username = order.User.UserName, email = order.User.Email, emailed,
                message = (await InvoiceFor(order, forCustomer: false)).Text(),
            });
        }

        private Task<Orders?> Load(Guid id) => Db.Orders.Include(o => o.Items).Include(o => o.User)
            .SingleOrDefaultAsync(o => o.Id == id && o.AtCounter && o.ServicerId == UserId);

        /// <summary>
        /// Whoever holds the link can open the account, so a laundry sees it only for a customer it registered itself.
        /// Any other customer gets it by email.
        /// </summary>
        private async Task<Invoice> InvoiceFor(Orders order, bool forCustomer)
        {
            var link = forCustomer || order.User.InvitedById == UserId ? await _users.InviteLink(order.User, Request) : null;
            var shop = await Shops.OwnShop(Db, UserId);
            return new Invoice(order, shop, link);
        }
    }
}
