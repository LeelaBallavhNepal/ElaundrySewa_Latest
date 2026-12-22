using ELaundry.Web.Core;
using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>Something to buy: a search on Flipkart, or a product when the API token is set.</summary>
    /// <param name="Art">Which of the app's pictures fits, by clothes name (the app's Art.forItem).</param>
    public record PickItem(string Title, string? Text, string Art, string Link, string? Image = null, double? Price = null, double? Mrp = null, string? OfferId = null);

    public record OutfitCombo(string Id, string Title, string Text, IReadOnlyList<PickItem> Items);

    /// <summary>
    /// Matches the clothes a customer sends for washing to things that go with them. All matching happens here,
    /// on our server: Flipkart only ever sees fixed search words, never a customer or their orders.
    /// </summary>
    public static class ShopPicks
    {
        /// <summary>
        /// Clothes words, and what to suggest with them. The search words go to Flipkart as they are. Order matters:
        /// a piece counts for the first look that names it, so a "sweatshirt" is winter wear, not a T-shirt, and a "t-shirt" isn't a shirt.
        /// </summary>
        public record Look(string[] Words, string For, (string Title, string Search, string Art)[] Picks);

        public static readonly Look[] Looks =
        {
            new(new[] { "jacket", "sweater", "hoodie", "sweatshirt", "woollen", "woolen", "cardigan" }, "your winter wear",
                new[] { ("Mufflers and caps", "winter cap muffler", "scarf"), ("Boots", "boots", "boot"), ("Thermals", "thermal wear", "t-shirt") }),
            new(new[] { "t-shirt", "tshirt", "t shirt", "tee" }, "your T-shirts",
                new[] { ("Jeans", "jeans", "jeans"), ("Sneakers", "casual sneakers", "sneaker"), ("Caps", "caps", "cap") }),
            new(new[] { "saree", "sari" }, "your sarees",
                new[] { ("Saree blouses", "readymade saree blouse", "blouse"), ("Jhumka earrings", "jhumka earrings", "jewellery"), ("Heeled sandals", "women heeled sandals", "heel"), ("Clutches", "women clutch bag", "bag") }),
            new(new[] { "lehenga", "sherwani" }, "your festive wear",
                new[] { ("Potli bags", "potli bag", "bag"), ("Juttis", "juttis mojari", "shoe"), ("Bangles", "bangles set", "jewellery") }),
            new(new[] { "kurta", "kurti" }, "your kurtas",
                new[] { ("Churidars", "churidar", "pants"), ("Dupattas", "dupatta", "dupatta"), ("Juttis", "juttis mojari", "shoe") }),
            new(new[] { "salwar", "suit set", "churidar" }, "your suits",
                new[] { ("Dupattas", "dupatta", "dupatta"), ("Juttis", "juttis mojari", "shoe"), ("Earrings", "earrings", "jewellery") }),
            new(new[] { "blazer", "coat", "suit" }, "your blazers and suits",
                new[] { ("Ties", "men ties", "shirt"), ("Formal shoes", "formal shoes", "shoe"), ("Leather belts", "leather belt", "belt") }),
            new(new[] { "shirt" }, "your shirts",
                new[] { ("Formal trousers", "formal trousers", "trousers"), ("Leather belts", "leather belt", "belt"), ("Formal shoes", "formal shoes", "shoe") }),
            new(new[] { "jean", "denim" }, "your jeans",
                new[] { ("T-shirts", "t-shirts", "t-shirt"), ("White sneakers", "white sneakers", "sneaker"), ("Belts", "casual belt", "belt") }),
            new(new[] { "trouser", "pant", "chino" }, "your trousers",
                new[] { ("Shirts", "casual shirts", "shirt"), ("Loafers", "loafers", "shoe"), ("Socks", "socks pack", "socks") }),
            new(new[] { "dress", "gown", "frock" }, "your dresses",
                new[] { ("Heels", "women heels", "heel"), ("Handbags", "women handbags", "bag"), ("Earrings", "earrings", "jewellery") }),
            new(new[] { "uniform", "school" }, "school uniforms",
                new[] { ("School shoes", "school shoes", "shoe"), ("School socks", "school socks", "socks"), ("School bags", "school bag", "bag") }),
            new(new[] { "shoe", "sneaker", "footwear" }, "your shoes",
                new[] { ("Shoe care kits", "shoe cleaner kit", "sponge"), ("Socks", "socks pack", "socks"), ("New sneakers", "sneakers", "sneaker") }),
            new(new[] { "bedsheet", "bed sheet", "pillow", "blanket", "quilt", "duvet", "comforter" }, "your bedding",
                new[] { ("Bedsheets", "double bedsheet", "bed"), ("Pillow covers", "pillow covers", "bed"), ("Blankets", "blanket", "bed") }),
            new(new[] { "curtain" }, "your curtains",
                new[] { ("Curtains", "curtains", "curtain"), ("Curtain rods", "curtain rod", "curtain") }),
            new(new[] { "towel" }, "your towels",
                new[] { ("Bath towels", "bath towel", "towel"), ("Bathrobes", "bathrobe", "coat") }),
        };

        /// <summary>For customers with no orders yet: a few that suit the season, picked afresh each day.</summary>
        public static (string Title, string Search, string Art)[] Trending(DateTime day) => day.Month switch
        {
            11 or 12 or 1 or 2 => new[] { ("Jackets", "jackets", "jacket"), ("Sweaters", "sweaters", "sweater"), ("Boots", "boots", "boot"), ("Mufflers", "muffler", "scarf"), ("Thermals", "thermal wear", "t-shirt"), ("Sneakers", "sneakers", "sneaker") },
            6 or 7 or 8 or 9 => new[] { ("Raincoats", "raincoat", "coat"), ("Umbrellas", "umbrella", "umbrella"), ("Flip-flops", "flip flops", "sandal"), ("Quick-dry T-shirts", "dry fit t-shirt", "t-shirt"), ("Laundry bags", "laundry bag", "basket") },
            _ => new[] { ("Cotton shirts", "cotton shirts", "shirt"), ("Kurtas", "cotton kurta", "kurta"), ("Sneakers", "sneakers", "sneaker"), ("Sunglasses", "sunglasses", "sunglasses"), ("Summer dresses", "summer dress", "dress") },
        };

        public static readonly (string Id, string Title, string Text, string[] Words, (string Title, string Search, string Art)[] Items)[] Combos =
        {
            ("office", "Office ready", "Shirt, trousers and formal shoes", new[] { "shirt", "trouser", "pant", "blazer", "suit" },
                new[] { ("Formal shirts", "men formal shirts", "shirt"), ("Formal trousers", "formal trousers", "trousers"), ("Formal shoes", "formal shoes", "shoe") }),
            ("weekend", "Weekend casual", "T-shirt, jeans and sneakers", new[] { "t-shirt", "tshirt", "jean", "denim" },
                new[] { ("T-shirts", "t-shirts", "t-shirt"), ("Jeans", "jeans", "jeans"), ("Sneakers", "casual sneakers", "sneaker") }),
            ("festive", "Festive ethnic", "Kurta, churidar and juttis", new[] { "kurta", "kurti", "sherwani", "lehenga" },
                new[] { ("Kurtas", "kurta", "kurta"), ("Churidars", "churidar", "pants"), ("Juttis", "juttis mojari", "shoe") }),
            ("saree", "Saree evening", "Blouse, jhumkas and a clutch", new[] { "saree", "sari" },
                new[] { ("Saree blouses", "readymade saree blouse", "blouse"), ("Jhumka earrings", "jhumka earrings", "jewellery"), ("Clutches", "women clutch bag", "bag") }),
            ("winter", "Winter layers", "Sweater, jacket and boots", new[] { "jacket", "sweater", "hoodie", "woollen", "woolen", "coat" },
                new[] { ("Sweaters", "sweaters", "sweater"), ("Jackets", "jackets", "jacket"), ("Boots", "boots", "boot") }),
            ("party", "Party night", "Dress, heels and a handbag", new[] { "dress", "gown", "frock" },
                new[] { ("Party dresses", "party dress", "dress"), ("Heels", "women heels", "heel"), ("Handbags", "women handbags", "bag") }),
        };

        public static bool Matches(string name, IEnumerable<string> words) =>
            words.Any(w => name.Contains(w, StringComparison.OrdinalIgnoreCase));

        /// <summary>The look for the clothes this customer washes most, with how many pieces matched.</summary>
        public static (Look Look, int Count)? BestLook(IReadOnlyList<(string Name, int Count)> washed)
        {
            // Each piece counts once, for the first look that names it (so "t-shirt" isn't also a "shirt").
            var counts = new Dictionary<Look, int>();
            foreach (var (name, count) in washed)
                if (Looks.FirstOrDefault(l => Matches(name, l.Words)) is Look look) counts[look] = counts.GetValueOrDefault(look) + count;
            return counts.Count == 0 ? null : counts.OrderByDescending(c => c.Value).Select(c => (c.Key, c.Value)).First();
        }

        /// <summary>Combos for the clothes washed most, then the season's, then the rest in a daily order.</summary>
        public static List<(string Id, string Title, string Text, string[] Words, (string Title, string Search, string Art)[] Items)> PickCombos(IReadOnlyList<(string Name, int Count)> washed, DateTime day, int take = 4)
        {
            var random = new Random(day.DayOfYear);
            return Combos.Select(c => new
            {
                Combo = c,
                Score = washed.Where(w => Matches(w.Name, c.Words)).Sum(w => w.Count),
                Season = c.Id == "winter" && day.Month is 11 or 12 or 1 or 2 ? 1 : 0,
                Shuffle = random.Next(),
            }).OrderByDescending(c => c.Score).ThenByDescending(c => c.Season).ThenBy(c => c.Shuffle).Take(take).Select(c => c.Combo).ToList();
        }
    }

    public class PromoSettingsRequest : IValidatableObject
    {
        [Required] public bool? PicksOn { get; set; }
        [Required] public bool? CombosOn { get; set; }
        [Required] public bool? DealsOn { get; set; }
        [Required] public bool? GameOn { get; set; }
        [Required(ErrorMessage = "Enter the game's name."), StringLength(80)] public string GameTitle { get; set; } = "";
        [StringLength(200)] public string? GameText { get; set; }
        [StringLength(1000)] public string? GameLink { get; set; }
        [StringLength(1000)] public string? GameAndroidLink { get; set; }
        [Required] public bool? AppAdsOn { get; set; }
        [Required] public bool? WebAdsOn { get; set; }

        public IEnumerable<ValidationResult> Validate(ValidationContext context)
        {
            foreach (var (link, name) in new[] { (GameLink, nameof(GameLink)), (GameAndroidLink, nameof(GameAndroidLink)) })
                if (!string.IsNullOrWhiteSpace(link) && (!Uri.TryCreate(link.Trim(), UriKind.Absolute, out var uri) || uri.Scheme != "https"))
                    yield return new ValidationResult("The link must start with https://", new[] { name });
            if (GameOn == true && string.IsNullOrWhiteSpace(GameLink) && string.IsNullOrWhiteSpace(GameAndroidLink))
                yield return new ValidationResult("Paste the game's App Store or Play Store link.", new[] { nameof(GameLink) });
        }
    }

    [ApiController, Route("api/mobile"), MobileAuthorize]
    public class MobileShopPicksController : ControllerBase
    {
        private const string Label = "Sponsored · Flipkart";
        private readonly ApplicationDbContext _db;
        private readonly Flipkart _flipkart;
        private readonly IConfiguration _config;

        public MobileShopPicksController(ApplicationDbContext db, Flipkart flipkart, IConfiguration config)
        {
            _db = db;
            _flipkart = flipkart;
            _config = config;
        }

        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        public static async Task<PromoSettings> Settings(ApplicationDbContext db) =>
            await db.PromoSettings.AsNoTracking().SingleOrDefaultAsync() ?? new PromoSettings();

        /// <summary>Things to buy that go with the customer's laundry, outfit combos, deals, the game banner and whether ads are on.</summary>
        [HttpGet("picks")]
        public async Task<IActionResult> Picks()
        {
            var settings = await Settings(_db);
            var today = DateTime.Today;

            // Clothes from this customer's orders. They stay here: only fixed search words leave the server.
            var washed = (await (from o in _db.Orders from i in o.Items
                                 where o.User.Id == UserId && o.OrderStatus != OrderStatus.Cancelled
                                 group i.ItemCount by i.ItemName ?? i.ItemType into g
                                 select new { Name = g.Key, Count = g.Sum() }).OrderByDescending(g => g.Count).Take(50).ToListAsync())
                .Where(w => w.Name != null).Select(w => (w.Name!, w.Count)).ToList();

            object? look = null;
            if (settings.PicksOn)
            {
                var best = ShopPicks.BestLook(washed);
                var picks = best?.Look.Picks ?? ShopPicks.Trending(today).OrderBy(_ => new Random(today.DayOfYear).Next()).Take(4).ToArray();
                look = new
                {
                    title = best == null ? "Trending this season" : "Complete the look",
                    reason = best == null ? "Picked for the weather" : $"Goes with {best.Value.Look.For}",
                    items = await Items(picks, best == null ? "trending" : "look"),
                };
            }

            var combos = new List<OutfitCombo>();
            if (settings.CombosOn)
                foreach (var c in ShopPicks.PickCombos(washed, today))
                    combos.Add(new OutfitCombo(c.Id, c.Title, c.Text,
                        c.Items.Select(i => new PickItem(i.Title, null, i.Art, _flipkart.SearchLink(i.Search, "combo-" + c.Id))).ToList()));

            var deals = new List<PickItem>();
            if (settings.DealsOn)
            {
                // The admin's own picks first (Offers, "Affiliate product link"), then Flipkart's deals of the day.
                var featured = await MobileOfferController.Showing(_db, OfferKind.Product).Take(10).Select(MobileOfferController.Row).ToListAsync();
                deals.AddRange(featured.Where(o => o.Link != null).Select(o => new PickItem(o.Title, o.Text, o.GoesWith ?? o.Title, _flipkart.Link(o.Link!, "featured"),
                    o.PictureVersion == null ? null : $"offers/{o.Id}/picture?v={o.PictureVersion:N}", OfferId: o.Id.ToString())));
                deals.AddRange((await _flipkart.DealsOfTheDay("deals")).Take(8).Select(d => new PickItem(d.Title, null, d.Title, d.Link, d.Image)));
            }

            object? game = null;
            if (settings.GameOn && (settings.GameLink ?? settings.GameAndroidLink) is string link
                // The admin may already list the game under Offers; it isn't shown twice.
                && !await MobileOfferController.Showing(_db, OfferKind.App).AnyAsync(o => o.Link == settings.GameLink || o.Link == settings.GameAndroidLink))
                game = new
                {
                    title = settings.GameTitle, text = settings.GameText,
                    ios = settings.GameLink ?? settings.GameAndroidLink, android = settings.GameAndroidLink ?? settings.GameLink,
                    store = OfferRow.StoreName(link),
                };

            return Ok(new
            {
                label = Label,
                // Without the affiliate id the links still open Flipkart, but earn nothing.
                sample = !_flipkart.HasAffiliateId,
                live = _flipkart.HasToken,
                look, combos, deals, game,
                ads = new { app = settings.AppAdsOn },
            });
        }

        private async Task<List<PickItem>> Items((string Title, string Search, string Art)[] picks, string place)
        {
            if (!_flipkart.HasToken)
                return picks.Select(p => new PickItem(p.Title, "See prices on Flipkart", p.Art, _flipkart.SearchLink(p.Search, place))).ToList();
            // With the API, one real product per idea, so the row stays varied. Searches are cached for everyone.
            var found = await Task.WhenAll(picks.Select(p => _flipkart.Search(p.Search, 3, place)));
            return picks.Zip(found, (p, products) => products.FirstOrDefault() is FlipkartProduct f
                ? new PickItem(f.Title, f.Brand, p.Art, f.Link, f.Image, f.Price, f.Mrp)
                : new PickItem(p.Title, "See prices on Flipkart", p.Art, _flipkart.SearchLink(p.Search, place))).ToList();
        }

        [HttpGet("admin/picks"), MobileAuthorize(Roles = "Admin")]
        public async Task<IActionResult> Get() => Ok(View(await Settings(_db)));

        [HttpPost("admin/picks"), MobileAuthorize(Roles = "Admin")]
        public async Task<IActionResult> Save(PromoSettingsRequest input)
        {
            static string? Clean(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();
            var s = await _db.PromoSettings.SingleOrDefaultAsync();
            if (s == null) _db.PromoSettings.Add(s = new PromoSettings());
            s.PicksOn = input.PicksOn!.Value;
            s.CombosOn = input.CombosOn!.Value;
            s.DealsOn = input.DealsOn!.Value;
            s.GameOn = input.GameOn!.Value;
            s.GameTitle = input.GameTitle.Trim();
            s.GameText = Clean(input.GameText);
            s.GameLink = Clean(input.GameLink);
            s.GameAndroidLink = Clean(input.GameAndroidLink);
            s.AppAdsOn = input.AppAdsOn!.Value;
            s.WebAdsOn = input.WebAdsOn!.Value;
            s.UpdatedOn = DateTime.Now;
            s.UpdatedBy = UserId;
            await _db.SaveChangesAsync();
            return Ok(View(s));
        }

        private object View(PromoSettings s) => new
        {
            s.PicksOn, s.CombosOn, s.DealsOn, s.GameOn, s.GameTitle, s.GameText, s.GameLink, s.GameAndroidLink, s.AppAdsOn, s.WebAdsOn,
            // What is set up on the server, so the admin knows why links earn nothing or ads don't show.
            flipkartId = _flipkart.HasAffiliateId,
            flipkartToken = _flipkart.HasToken,
            adSense = WebAds.Client(_config) != null,
        };
    }
}
