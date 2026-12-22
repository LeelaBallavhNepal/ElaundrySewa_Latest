using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>
    /// Old clothes customers give away with a pickup. The laundry counts and takes them with the order and passes
    /// them on to people who need them; the customer gets coins for each piece taken.
    /// </summary>
    public static class Donations
    {
        public const int MostPieces = 30;

        /// <summary>Notes what the laundry took at pickup and gives the coins. Part of the pickup's transaction; the caller saves.</summary>
        public static async Task Collected(ApplicationDbContext db, Guid orderId, int? donated)
        {
            var o = await db.Orders.SingleAsync(o => o.Id == orderId);
            if (o.DonatePieces == 0 && donated is null or 0) return;
            o.DonatedPieces = Math.Clamp(donated ?? o.DonatePieces, 0, 100);
            var s = await Rewards.Settings(db);
            var userId = await db.Orders.Where(x => x.Id == orderId).Select(x => x.User.Id).SingleAsync();
            var coins = s.IsOn ? o.DonatedPieces.Value * s.CoinsPerDonatedPiece : 0;
            if (coins > 0) Rewards.Add(db, $"donation:{orderId}", userId, coins, CoinKind.Donation, orderId);
            await db.SaveChangesAsync();
        }

        /// <summary>Pieces this customer has given away so far.</summary>
        public static async Task<int> Given(ApplicationDbContext db, string userId) =>
            await db.Orders.Where(o => o.User.Id == userId).SumAsync(o => o.DonatedPieces) ?? 0;
    }

    /// <summary>Features shown as "coming soon", which customers can ask to hear about.</summary>
    public static class ComingSoon
    {
        public static readonly IReadOnlyDictionary<string, string> Features = new Dictionary<string, string>
        {
            ["sell"] = "Sell old clothes",
            ["repair"] = "Repair and alter",
            // For laundries: tools to run and grow the business, beyond laundry orders.
            ["supplies"] = "Wholesale supplies",
            ["loans"] = "Business loans",
            ["staff"] = "Staff and payroll",
            ["website"] = "Your own shop website",
        };

        /// <summary>The ones shown to laundries on their home page.</summary>
        public static readonly string[] ForLaundries = { "supplies", "loans", "staff", "website" };
    }

    [ApiController, Route("api/mobile/interest"), MobileAuthorize]
    public class MobileInterestController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobileInterestController(ApplicationDbContext db) { _db = db; }
        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        /// <summary>The coming-soon features this customer asked to hear about.</summary>
        [HttpGet]
        public async Task<IActionResult> Mine() =>
            Ok(await _db.FeatureInterests.Where(f => f.UserId == UserId).Select(f => f.Feature).ToListAsync());

        [HttpPost("{feature}")]
        public async Task<IActionResult> Add(string feature)
        {
            if (!ComingSoon.Features.ContainsKey(feature)) return NotFound(new { message = "There is no such feature." });
            if (!await _db.FeatureInterests.AnyAsync(f => f.UserId == UserId && f.Feature == feature))
            {
                _db.FeatureInterests.Add(new FeatureInterest { UserId = UserId, Feature = feature, At = DateTime.Now });
                try { await _db.SaveChangesAsync(); }
                catch (DbUpdateException) { } // asked twice at once: once is enough
            }
            return Ok(new { feature, message = $"We'll let you know when {ComingSoon.Features[feature]} opens." });
        }
    }

    public class DonationSettingsRequest
    {
        [Required, Range(0, 1000, ErrorMessage = "Coins per donated piece must be from 0 to 1000.")] public int? CoinsPerPiece { get; set; }
    }

    [ApiController, Route("api/mobile/admin/donations"), MobileAuthorize(Roles = "Admin")]
    public class MobileDonationAdminController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobileDonationAdminController(ApplicationDbContext db) { _db = db; }

        [HttpGet]
        public async Task<IActionResult> Get()
        {
            var monthStart = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1);
            var given = _db.Orders.Where(o => o.DonatedPieces > 0);
            var byLaundry = await given.GroupBy(o => o.ShopName ?? "Website orders")
                .Select(g => new { name = g.Key, pieces = g.Sum(o => o.DonatedPieces) ?? 0, orders = g.Count() })
                .OrderByDescending(g => g.pieces).Take(50).ToListAsync();
            var interest = await _db.FeatureInterests.GroupBy(f => f.Feature).Select(g => new { g.Key, Count = g.Count() }).ToDictionaryAsync(g => g.Key, g => g.Count);
            return Ok(new
            {
                coinsPerPiece = (await Rewards.Settings(_db)).CoinsPerDonatedPiece,
                pieces = await given.SumAsync(o => o.DonatedPieces) ?? 0,
                piecesMonth = await given.Where(o => o.OrderedOn >= monthStart).SumAsync(o => o.DonatedPieces) ?? 0,
                donors = await given.Select(o => o.User.Id).Distinct().CountAsync(),
                // Promised on orders not picked up yet.
                waiting = await _db.Orders.Where(o => o.DonatePieces > 0 && o.DonatedPieces == null
                    && (o.OrderStatus == OrderStatus.Confirmed || o.OrderStatus == OrderStatus.ForPickup)).SumAsync(o => (int?)o.DonatePieces) ?? 0,
                byLaundry,
                comingSoon = ComingSoon.Features.Select(f => new { id = f.Key, name = f.Value, asked = interest.GetValueOrDefault(f.Key) }),
            });
        }

        [HttpPost("settings")]
        public async Task<IActionResult> Save(DonationSettingsRequest input)
        {
            var s = await _db.RewardSettings.SingleOrDefaultAsync();
            if (s == null) _db.RewardSettings.Add(s = new RewardSettings());
            s.CoinsPerDonatedPiece = input.CoinsPerPiece!.Value;
            await _db.SaveChangesAsync();
            return await Get();
        }
    }
}
