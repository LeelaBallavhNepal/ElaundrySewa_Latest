using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    public record ShopCard(string Id, string Name, string? About, string? Area, string? Logo, IEnumerable<string> Services, double? Km, double? Rating, int Ratings, int Orders);

    public static class ShopFinder
    {
        /// <summary>Open shops matching a search, with rating, popularity and, when the customer shares a place, distance.</summary>
        public static async Task<List<ShopCard>> Find(ApplicationDbContext db, string? search, string? service, double? minRating, string? sort, double? lat, double? lng, int take = 100)
        {
            var query = Shops.Open(db);
            search = search?.Trim();
            if (!string.IsNullOrEmpty(search))
                query = query.Where(s => s.Name.Contains(search) || s.Area!.Contains(search)
                    || db.ShopItems.Any(i => i.LaundryId == s.LaundryId && i.IsActive && (i.Name.Contains(search) || i.Service.Contains(search))));
            if (!string.IsNullOrEmpty(service)) query = query.Where(s => db.ShopItems.Any(i => i.LaundryId == s.LaundryId && i.IsActive && i.Service == service));
            var shops = await query.Select(s => new
            {
                s.LaundryId, s.Name, s.About, s.Area, s.LogoVersion, s.Latitude, s.Longitude,
                Count = db.ShopRatings.Count(r => r.LaundryId == s.LaundryId),
                Stars = db.ShopRatings.Where(r => r.LaundryId == s.LaundryId).Sum(r => (int?)r.Stars) ?? 0,
                Orders = db.Orders.Count(o => o.ServicerId == s.LaundryId && o.OrderStatus == OrderStatus.Completed),
            }).ToListAsync();

            var found = shops.Select(s => new
            {
                Shop = s,
                Km = lat is double a && lng is double b && s.Latitude is double c && s.Longitude is double d ? Distance(a, b, c, d) : (double?)null,
                Average = s.Count == 0 ? (double?)null : Math.Round((double)s.Stars / s.Count, 1),
                // One five-star rating should not beat fifty that average 4.8.
                Score = (s.Stars + 3.5 * 3) / (s.Count + 3),
            }).Where(s => minRating == null || s.Average >= minRating);
            var sorted = sort switch
            {
                "near" => found.OrderBy(s => s.Km ?? double.MaxValue).ThenByDescending(s => s.Score),
                "orders" => found.OrderByDescending(s => s.Shop.Orders).ThenByDescending(s => s.Score),
                "top" => found.OrderByDescending(s => s.Score).ThenByDescending(s => s.Shop.Orders),
                _ => found.OrderBy(s => s.Shop.Name),
            };
            var page = sorted.ThenBy(s => s.Shop.Name).ThenBy(s => s.Shop.LaundryId).Take(take).ToList();
            var ids = page.Select(s => s.Shop.LaundryId).ToList();
            var services = (await db.ShopItems.Where(i => ids.Contains(i.LaundryId) && i.IsActive).Select(i => new { i.LaundryId, i.Service }).Distinct().ToListAsync())
                .ToLookup(i => i.LaundryId, i => i.Service);
            return page.Select(s => new ShopCard(s.Shop.LaundryId, s.Shop.Name, s.Shop.About, s.Shop.Area, Shops.LogoUrl(s.Shop.LaundryId, s.Shop.LogoVersion),
                services[s.Shop.LaundryId].OrderBy(x => x), s.Km is double km ? Math.Round(km, 1) : null, s.Average, s.Shop.Count, s.Shop.Orders)).ToList();
        }

        private static double Distance(double lat1, double lng1, double lat2, double lng2)
        {
            static double Rad(double d) => d * Math.PI / 180;
            var h = Math.Pow(Math.Sin(Rad(lat2 - lat1) / 2), 2) + Math.Cos(Rad(lat1)) * Math.Cos(Rad(lat2)) * Math.Pow(Math.Sin(Rad(lng2 - lng1) / 2), 2);
            return 2 * 6371 * Math.Asin(Math.Min(1, Math.Sqrt(h)));
        }
    }

    public class RatingRequest
    {
        [Required, Range(1, 5, ErrorMessage = "Choose 1 to 5 stars.")] public int? Stars { get; set; }
        [StringLength(300)] public string? Comment { get; set; }
        /// <summary>Garment care, speed and service, 1 to 5 each. Optional.</summary>
        [Range(1, 5)] public int? Care { get; set; }
        [Range(1, 5)] public int? Speed { get; set; }
        [Range(1, 5)] public int? Service { get; set; }
    }

    [ApiController, Route("api/mobile"), MobileAuthorize]
    public class MobileHomeController : ControllerBase
    {
        private const int RemindAfterDays = 7;
        private readonly ApplicationDbContext _db;
        public MobileHomeController(ApplicationDbContext db) { _db = db; }

        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        private Task<List<OfferRow>> Offers(OfferKind kind) =>
            MobileOfferController.Showing(_db, kind).Take(20).Select(MobileOfferController.Row).ToListAsync();

        [HttpGet("home")]
        public async Task<IActionResult> Home([Range(-90, 90)] double? lat = null, [Range(-180, 180)] double? lng = null)
        {
            var washed = await (from o in _db.Orders from i in o.Items
                                where o.User.Id == UserId && o.OrderStatus == OrderStatus.Completed
                                group i.ItemCount by i.ItemName ?? i.ItemType into g
                                select new { Name = g.Key, Count = g.Sum() }).OrderByDescending(g => g.Count).Take(50).ToListAsync();
            // Products for the clothes this customer washes most come first.
            var products = (await Offers(OfferKind.Product)).Select(p =>
            {
                var words = (p.GoesWith ?? "").Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries);
                var hits = washed.Where(w => words.Any(x => w.Name.Contains(x, StringComparison.OrdinalIgnoreCase))).ToList();
                return (Product: p, Count: hits.Sum(h => h.Count), Washed: hits.FirstOrDefault()?.Name);
            }).OrderByDescending(p => p.Count).ToList();

            var near = lat == null || lng == null ? new() : (await ShopFinder.Find(_db, null, null, null, "near", lat, lng, 10)).Where(s => s.Km != null).ToList();
            var top = await ShopFinder.Find(_db, null, null, null, "top", lat, lng, 10);
            var settings = await Rewards.Settings(_db);
            var balance = await Rewards.Balance(_db, UserId);
            var canSpin = settings.IsOn && await Rewards.CanSpin(_db, UserId);

            var last = await _db.Orders.Where(o => o.User.Id == UserId && o.OrderStatus == OrderStatus.Completed).OrderByDescending(o => o.LastUpdatedOn)
                .Select(o => new { o.Id, o.LastUpdatedOn, o.ShopName, Rated = o.ServicerId == null || _db.ShopRatings.Any(r => r.OrderId == o.Id) }).FirstOrDefaultAsync();
            var busy = await _db.Orders.AnyAsync(o => o.User.Id == UserId && o.OrderStatus != OrderStatus.Completed && o.OrderStatus != OrderStatus.Cancelled
                && !Dashboards.NotPlaced.Contains(o.OrderStatus));

            var notes = new List<object>();
            void Note(string id, string title, string text, string action, string? target = null) => notes.Add(new { id, title, text, action, target });
            if (last is { Rated: false }) Note($"rate:{last.Id}", "How did we do?", $"Rate {last.ShopName ?? "your laundry"} for your last order.", "rate", last.Id.ToString());
            if (last != null && !busy && (DateTime.Today - last.LastUpdatedOn.Date).Days is var days && days >= RemindAfterDays)
                Note($"wash:{DateTime.Today:yyyyMMdd}", "Oh! Are your clothes dirty again?", $"It's been {days} days since your last wash. We'll pick them up.", "order");
            if (products.Count > 0 && products[0].Count > 0)
            {
                var (p, count, name) = products[0];
                Note($"buy:{p.Id}", $"Your {name} has worked hard", $"Washed {count} {(count == 1 ? "time" : "times")}. Time for a new one? {p.Title}", "offer", p.Id.ToString());
            }
            if (canSpin) Note($"spin:{DateTime.Today:yyyyMMdd}", "Your free spin is ready", "Spin the wheel and win coins.", "spin");
            if (settings.IsOn && balance >= settings.CoinsPerRupee * 10)
                Note("coins", $"You have {balance} coins", $"They're worth ₹{balance / settings.CoinsPerRupee} off your orders.", "wallet");
            if ((near.FirstOrDefault() ?? top.FirstOrDefault()) is ShopCard s)
                Note($"shop:{s.Id}", near.Count > 0 ? $"{s.Name} is {s.Km:0.#} km away" : $"{s.Name} is a top laundry",
                    s.Rating == null ? "Open for orders now." : $"Rated {s.Rating:0.0} by {s.Ratings} {(s.Ratings == 1 ? "customer" : "customers")}.", "shop", s.Id);

            return Ok(new
            {
                banners = (await Offers(OfferKind.Banner)).Select(o => o.View()),
                products = products.Select(p => p.Product.View()),
                apps = (await Offers(OfferKind.App)).Select(o => o.View()),
                near, top,
                rewards = new
                {
                    on = settings.IsOn, balance, canSpin, settings.CoinsPerAd, adsLeft = await Rewards.AdsLeft(_db, settings, UserId),
                    settings.ReferrerCoins, settings.FriendCoins,
                },
                notes,
                // Old clothes given away so far, and the coming-soon features they asked to hear about.
                giving = new
                {
                    donated = await Donations.Given(_db, UserId),
                    coinsPerPiece = settings.IsOn ? settings.CoinsPerDonatedPiece : 0,
                    asked = await _db.FeatureInterests.Where(f => f.UserId == UserId).Select(f => f.Feature).ToListAsync(),
                },
                // The phone shows this by itself if the customer turned reminders on.
                remindOn = last == null || busy ? (DateTime?)null : last.LastUpdatedOn.Date.AddDays(RemindAfterDays).AddHours(10),
            });
        }

        [HttpGet("shops/{id}/ratings")]
        public async Task<IActionResult> Ratings(string id)
        {
            var ratings = _db.ShopRatings.AsNoTracking().Where(r => r.LaundryId == id);
            var counts = await ratings.GroupBy(r => r.Stars).Select(g => new { g.Key, Count = g.Count() }).ToDictionaryAsync(g => g.Key, g => g.Count);
            var total = counts.Values.Sum();
            var latest = await (from r in ratings join o in _db.Orders on r.OrderId equals o.Id orderby r.At descending
                                select new { r.Stars, r.Care, r.Speed, r.Service, r.Comment, r.At, name = o.User.FirstName }).Take(50).ToListAsync();
            // The average of each part, over the ratings that have it.
            var parts = await ratings.GroupBy(r => 1).Select(g => new { care = g.Average(r => (double?)r.Care), speed = g.Average(r => (double?)r.Speed), service = g.Average(r => (double?)r.Service) }).SingleOrDefaultAsync();
            return Ok(new
            {
                average = total == 0 ? (double?)null : Math.Round(counts.Sum(c => (double)c.Key * c.Value) / total, 1),
                count = total,
                stars = Enumerable.Range(1, 5).Select(s => counts.GetValueOrDefault(s)),
                care = parts?.care is double care ? Math.Round(care, 1) : (double?)null,
                speed = parts?.speed is double speed ? Math.Round(speed, 1) : (double?)null,
                service = parts?.service is double service ? Math.Round(service, 1) : (double?)null,
                latest,
            });
        }

        [HttpPost("orders/{id}/rating")]
        public async Task<IActionResult> Rate(Guid id, RatingRequest input, [FromServices] Notifier notify)
        {
            var order = await _db.Orders.AsNoTracking().Where(o => o.Id == id && o.User.Id == UserId).Select(o => new { o.OrderStatus, o.ServicerId }).SingleOrDefaultAsync();
            if (order == null) return NotFound(new { message = "Order not found." });
            if (order.OrderStatus != OrderStatus.Completed || order.ServicerId == null) return Conflict(new { message = "You can rate an order once it's delivered." });
            var rating = await _db.ShopRatings.SingleOrDefaultAsync(r => r.OrderId == id);
            var first = rating == null;
            if (rating == null) _db.ShopRatings.Add(rating = new ShopRating { OrderId = id, LaundryId = order.ServicerId });
            rating.Stars = input.Stars!.Value;
            rating.Comment = string.IsNullOrWhiteSpace(input.Comment) ? null : input.Comment.Trim();
            rating.Care = input.Care;
            rating.Speed = input.Speed;
            rating.Service = input.Service;
            rating.At = DateTime.Now;
            await _db.SaveChangesAsync();
            if (first) await notify.NewRating(_db, order.ServicerId, id, rating.Stars);
            return NoContent();
        }
    }
}
