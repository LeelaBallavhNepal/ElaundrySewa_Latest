using ELaundry.Web.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.ComponentModel.DataAnnotations;
using System.Linq.Expressions;

namespace ELaundry.Web.Mobile
{
    /// <summary>An offer without the picture's bytes.</summary>
    public record OfferRow(Guid Id, OfferKind Kind, string Title, string? Text, string? Link, string? Style, string? GoesWith,
        DateTime? StartsOn, DateTime? EndsOn, bool IsActive, Guid? PictureVersion, int Opened)
    {
        public object View() => new
        {
            Id, kind = Kind.ToString(), Title, Text, Link, Style, GoesWith,
            startsOn = StartsOn?.ToString("yyyy-MM-dd"), endsOn = EndsOn?.ToString("yyyy-MM-dd"), active = IsActive,
            picture = PictureVersion == null ? null : $"offers/{Id}/picture?v={PictureVersion:N}", store = StoreName(Link), Opened,
        };

        /// <summary>Where a link leads, so customers know before they tap.</summary>
        public static string? StoreName(string? link)
        {
            if (!Uri.TryCreate(link, UriKind.Absolute, out var uri)) return null;
            var host = uri.Host.ToLowerInvariant();
            bool Is(params string[] names) => names.Any(n => host == n || host.EndsWith("." + n));
            return Is("flipkart.com", "fkrt.it", "fkrt.cc", "fkrt.co") ? "Flipkart"
                : Is("myntra.com", "myntr.it", "myntr.in") ? "Myntra"
                : Is("play.google.com") ? "Google Play"
                : Is("apps.apple.com") ? "App Store"
                : host.StartsWith("www.") ? host[4..] : host;
        }
    }

    public class OfferRequest : IValidatableObject
    {
        [Required, EnumDataType(typeof(OfferKind))] public string Kind { get; set; } = "";
        [Required(ErrorMessage = "Enter a title."), StringLength(80)] public string Title { get; set; } = "";
        [StringLength(200)] public string? Text { get; set; }
        [StringLength(1000)] public string? Link { get; set; }
        /// <summary>Banners: tip, special, festive or deal (a discount). Apps: game, to list it under games.</summary>
        [RegularExpression("^(tip|special|festive|deal|game)$")] public string? Style { get; set; }
        [StringLength(80)] public string? GoesWith { get; set; }
        public DateTime? StartsOn { get; set; }
        public DateTime? EndsOn { get; set; }
        [Required] public bool? Active { get; set; }

        public IEnumerable<ValidationResult> Validate(ValidationContext context)
        {
            if (string.IsNullOrWhiteSpace(Link))
            {
                if (Kind is nameof(OfferKind.Product) or nameof(OfferKind.App)) yield return new ValidationResult("Paste the link.", new[] { nameof(Link) });
            }
            else if (!Uri.TryCreate(Link.Trim(), UriKind.Absolute, out var uri) || uri.Scheme != "https")
                yield return new ValidationResult("The link must start with https://", new[] { nameof(Link) });
            if (EndsOn < StartsOn) yield return new ValidationResult("The last day is before the first day.", new[] { nameof(EndsOn) });
            if (Style == "game" ? Kind != nameof(OfferKind.App) : Style != null && Kind != nameof(OfferKind.Banner))
                yield return new ValidationResult(Style == "game" ? "Only apps can be games." : "Only banners have this style.", new[] { nameof(Style) });
        }
    }

    [ApiController, Route("api/mobile/offers"), MobileAuthorize]
    public class MobileOfferController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobileOfferController(ApplicationDbContext db) { _db = db; }

        public static readonly Expression<Func<Offer, OfferRow>> Row = o => new OfferRow(o.Id, o.Kind, o.Title, o.Text, o.Link, o.Style, o.GoesWith,
            o.StartsOn, o.EndsOn, o.IsActive, o.PictureVersion, o.Opened);

        public static IQueryable<Offer> Showing(ApplicationDbContext db, OfferKind kind) =>
            db.Offers.AsNoTracking().Where(o => o.Kind == kind && o.IsActive
                && (o.StartsOn == null || o.StartsOn <= DateTime.Today) && (o.EndsOn == null || o.EndsOn >= DateTime.Today))
                .OrderByDescending(o => o.CreatedOn);

        [HttpGet("{id}/picture"), AllowAnonymous, ResponseCache(Duration = 31536000)]
        public async Task<IActionResult> Picture(Guid id)
        {
            var p = await _db.Offers.AsNoTracking().Where(o => o.Id == id && o.Picture != null).Select(o => new { o.Picture, o.PictureType }).SingleOrDefaultAsync();
            if (p == null) return NotFound();
            Response.Headers.XContentTypeOptions = "nosniff";
            return File(p.Picture!, p.PictureType!);
        }

        [HttpPost("{id}/opened")]
        public async Task<IActionResult> Opened(Guid id)
        {
            await _db.Offers.Where(o => o.Id == id).ExecuteUpdateAsync(s => s.SetProperty(o => o.Opened, o => o.Opened + 1));
            return NoContent();
        }
    }

    [ApiController, Route("api/mobile/admin/offers"), MobileAuthorize(Roles = "Admin")]
    public class MobileOfferAdminController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobileOfferAdminController(ApplicationDbContext db) { _db = db; }

        [HttpGet]
        public async Task<IActionResult> List() =>
            Ok((await _db.Offers.AsNoTracking().OrderBy(o => o.Kind).ThenByDescending(o => o.CreatedOn).Select(MobileOfferController.Row).ToListAsync()).Select(o => o.View()));

        private async Task<IActionResult> One(Guid id) =>
            Ok((await _db.Offers.AsNoTracking().Where(o => o.Id == id).Select(MobileOfferController.Row).SingleAsync()).View());

        [HttpPost]
        public Task<IActionResult> Create(OfferRequest input)
        {
            var offer = new Offer { Id = Guid.NewGuid(), CreatedOn = DateTime.Now };
            _db.Offers.Add(offer);
            return Save(offer, input);
        }

        [HttpPost("{id:guid}")]
        public async Task<IActionResult> Change(Guid id, OfferRequest input) =>
            await _db.Offers.SingleOrDefaultAsync(o => o.Id == id) is Offer offer ? await Save(offer, input) : Gone();

        private async Task<IActionResult> Save(Offer o, OfferRequest input)
        {
            static string? Clean(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();
            o.Kind = Enum.Parse<OfferKind>(input.Kind);
            o.Title = input.Title.Trim();
            o.Text = Clean(input.Text);
            o.Link = Clean(input.Link);
            o.Style = o.Kind switch { OfferKind.Banner => input.Style ?? "tip", OfferKind.App => input.Style, _ => null };
            // Products: the clothes they go with. Games: when to show them (waiting, washing, delivery).
            o.GoesWith = o.Kind == OfferKind.Product || o.Style == "game" ? Clean(input.GoesWith) : null;
            o.StartsOn = input.StartsOn?.Date;
            o.EndsOn = input.EndsOn?.Date;
            o.IsActive = input.Active!.Value;
            await _db.SaveChangesAsync();
            return await One(o.Id);
        }

        [HttpPost("{id:guid}/picture"), RequestSizeLimit(2_500_000)]
        public async Task<IActionResult> SavePicture(Guid id, IFormFile picture)
        {
            using var ms = new MemoryStream();
            await picture.CopyToAsync(ms);
            var bytes = ms.ToArray();
            var type = Photo.TypeOf(bytes);
            if (type == null || bytes.Length > 2_000_000) return BadRequest(new { message = "Choose a JPEG, PNG or WebP picture under 2 MB." });
            var o = await _db.Offers.SingleOrDefaultAsync(o => o.Id == id);
            if (o == null) return Gone();
            (o.Picture, o.PictureType, o.PictureVersion) = (bytes, type, Guid.NewGuid());
            await _db.SaveChangesAsync();
            return await One(id);
        }

        [HttpDelete("{id:guid}")]
        public async Task<IActionResult> Delete(Guid id)
        {
            await _db.Offers.Where(o => o.Id == id).ExecuteDeleteAsync();
            return NoContent();
        }

        private IActionResult Gone() => NotFound(new { message = "This was already deleted." });
    }
}
