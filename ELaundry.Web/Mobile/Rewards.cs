using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using System.Security.Cryptography;

namespace ELaundry.Web.Mobile
{
    public static class Rewards
    {
        public const int AdSeconds = 10;

        /// <summary>True when the app plays ads from an ad network (AdMob), so "Watch and earn" works without the admin's own ads.</summary>
        public static bool NetworkAds { get; set; }

        public static async Task<RewardSettings> Settings(ApplicationDbContext db) =>
            await db.RewardSettings.AsNoTracking().SingleOrDefaultAsync() ?? new RewardSettings();

        public static async Task<int> Balance(ApplicationDbContext db, string userId) =>
            await db.CoinEntries.Where(c => c.UserId == userId).SumAsync(c => (int?)c.Coins) ?? 0;

        /// <summary>Whole rupees off an order. The platform pays for it, not the laundry.</summary>
        public static int Discount(RewardSettings s, int balance, double clothes) =>
            s.IsOn ? Math.Max(0, Math.Min(balance / s.CoinsPerRupee, (int)Math.Floor(clothes * s.MaxDiscountPercent / 100))) : 0;

        /// <summary>One change at a time per customer, so the same coins can't be spent twice. Needs an open transaction.</summary>
        public static Task Lock(ApplicationDbContext db, string userId) =>
            db.Database.ExecuteSqlInterpolatedAsync($"SELECT 1 FROM AspNetUsers WITH (UPDLOCK, ROWLOCK) WHERE Id = {userId}");

        /// <summary>Gives the reward for a delivered order, or the coins back for a cancelled one. The caller saves.</summary>
        public static async Task OrderEnded(ApplicationDbContext db, Guid orderId, bool delivered)
        {
            var o = await db.Orders.AsNoTracking().Where(o => o.Id == orderId).Select(o => new { UserId = o.User.Id, o.Amount, o.CoinsUsed }).SingleAsync();
            var settings = await Settings(db);
            var coins = !delivered ? o.CoinsUsed : settings.IsOn ? (int)(o.Amount * settings.CoinsPer100Rupees / 100) : 0;
            if (coins > 0) Add(db, $"{(delivered ? "reward" : "return")}:{orderId}", o.UserId, coins, delivered ? CoinKind.OrderReward : CoinKind.Returned, orderId);
        }

        public static void Add(ApplicationDbContext db, string id, string userId, int coins, CoinKind kind, Guid? orderId = null) =>
            db.CoinEntries.Add(new CoinEntry { Id = id, UserId = userId, Coins = coins, Kind = kind, OrderId = orderId, At = DateTime.Now });

        private static string SpinId(string userId) => $"spin:{userId}:{DateTime.Today:yyyyMMdd}";

        public static async Task<bool> CanSpin(ApplicationDbContext db, string userId)
        {
            var id = SpinId(userId);
            return !await db.CoinEntries.AnyAsync(c => c.Id == id);
        }

        public static void AddSpin(ApplicationDbContext db, string userId, int coins) => Add(db, SpinId(userId), userId, coins, CoinKind.Spin);

        private static Task<int> AdsToday(ApplicationDbContext db, string userId) =>
            db.CoinEntries.CountAsync(c => c.UserId == userId && c.Kind == CoinKind.Ad && c.At >= DateTime.Today);

        public static async Task<int> AdsLeft(ApplicationDbContext db, RewardSettings s, string userId) =>
            s.IsOn && (NetworkAds || await MobileOfferController.Showing(db, OfferKind.Ad).AnyAsync()) ? Math.Max(0, s.AdsPerDay - await AdsToday(db, userId)) : 0;

        /// <summary>One slice of the wheel: coins, a deal to shop, or "better luck next time".</summary>
        public record Slice(string Kind, int Coins);

        /// <summary>The coin prizes with a miss or a deal between each, so the wheel mixes them. Deals only while some are showing.</summary>
        public static List<Slice> Wheel(RewardSettings s, bool deals)
        {
            var slices = new List<Slice>();
            foreach (var (prize, i) in s.Prizes().Select((p, i) => (p, i)))
            {
                slices.Add(new Slice("coins", prize));
                slices.Add(new Slice(deals && i % 2 == 1 ? "deal" : "none", 0));
            }
            return slices;
        }

        /// <summary>Coins weigh as in <see cref="Pick"/>; a miss half as often as the smallest prize, a deal a little more than that.</summary>
        public static int PickSlice(List<Slice> slices)
        {
            var smallest = slices.Where(s => s.Kind == "coins").Select(s => s.Coins).DefaultIfEmpty(1).Min();
            var weights = slices.Select(s => s.Kind switch { "coins" => 1.0 / s.Coins, "deal" => .6 / smallest, _ => .5 / smallest }).ToList();
            var at = RandomNumberGenerator.GetInt32(int.MaxValue) / (double)int.MaxValue * weights.Sum();
            for (var i = 0; i < weights.Count; i++)
                if ((at -= weights[i]) <= 0) return i;
            return weights.Count - 1;
        }

        /// <summary>A prize of 100 comes up ten times less often than one of 10.</summary>
        public static int Pick(List<int> prizes)
        {
            var weights = prizes.Select(p => 1.0 / p).ToList();
            var at = RandomNumberGenerator.GetInt32(int.MaxValue) / (double)int.MaxValue * weights.Sum();
            for (var i = 0; i < weights.Count; i++)
                if ((at -= weights[i]) <= 0) return i;
            return weights.Count - 1;
        }
    }

    [ApiController, Route("api/mobile/wallet"), MobileAuthorize]
    public class MobileWalletController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IMemoryCache _cache;
        private readonly Core.Flipkart _flipkart;
        public MobileWalletController(ApplicationDbContext db, IMemoryCache cache, Core.Flipkart flipkart) { _db = db; _cache = cache; _flipkart = flipkart; }

        private Task<bool> HasDeals() => MobileOfferController.Showing(_db, OfferKind.Product).AnyAsync(o => o.Link != null);

        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        [HttpGet]
        public async Task<IActionResult> Wallet()
        {
            var s = await Rewards.Settings(_db);
            var entries = await _db.CoinEntries.AsNoTracking().Where(c => c.UserId == UserId).OrderByDescending(c => c.At).Take(50).ToListAsync();
            return Ok(new
            {
                on = s.IsOn,
                balance = await Rewards.Balance(_db, UserId),
                s.CoinsPerRupee, s.MaxDiscountPercent, s.CoinsPer100Rupees, s.CoinsPerAd,
                prizes = s.Prizes(),
                wheel = Rewards.Wheel(s, await HasDeals()).Select(w => new { kind = w.Kind, coins = w.Coins }),
                canSpin = s.IsOn && await Rewards.CanSpin(_db, UserId),
                adsLeft = await Rewards.AdsLeft(_db, s, UserId),
                s.CoinsPerDonatedPiece,
                donated = await Donations.Given(_db, UserId),
                s.ReferrerCoins, s.FriendCoins,
                // A spin that won no coins is only kept to allow one spin a day.
                entries = entries.Where(e => e.Coins != 0).Select(e => new
                {
                    e.Coins,
                    // A referral is either for inviting a friend or for joining with a friend's code.
                    kind = e.Kind == CoinKind.Referral && e.Id.StartsWith(Referrals.FriendEntry("")) ? "Joined" : e.Kind.ToString(),
                    e.At, order = e.OrderId == null ? null : OrderView.Number(e.OrderId.Value),
                }),
            });
        }

        [HttpPost("spin")]
        public async Task<IActionResult> Spin()
        {
            var s = await Rewards.Settings(_db);
            if (!s.IsOn) return Off();
            var wheel = Rewards.Wheel(s, await HasDeals());
            var index = Rewards.PickSlice(wheel);
            var won = wheel[index];
            object? deal = null;
            if (won.Kind == "deal")
            {
                var deals = await MobileOfferController.Showing(_db, OfferKind.Product).Where(o => o.Link != null).Select(MobileOfferController.Row).Take(20).ToListAsync();
                if (deals.Count == 0) won = new Rewards.Slice("none", 0);
                else
                {
                    var row = deals[RandomNumberGenerator.GetInt32(deals.Count)];
                    deal = (row with { Link = _flipkart.Link(row.Link!, "spin") }).View();
                }
            }
            await using var tx = await _db.Database.BeginTransactionAsync();
            await Rewards.Lock(_db, UserId);
            if (!await Rewards.CanSpin(_db, UserId)) return Conflict(new { message = "You've had today's spin. Come back tomorrow." });
            // Kept even with no coins: it is what allows one spin a day.
            Rewards.AddSpin(_db, UserId, won.Coins);
            await _db.SaveChangesAsync();
            await tx.CommitAsync();
            return Ok(new { index, kind = won.Kind, coins = won.Coins, deal });
        }

        /// <summary>Picks an ad and notes when it started, so coins can't be claimed without the wait.</summary>
        [HttpPost("ad")]
        public async Task<IActionResult> StartAd()
        {
            var s = await Rewards.Settings(_db);
            if (!s.IsOn) return Off();
            if (await Rewards.AdsLeft(_db, s, UserId) == 0) return NoMoreAds();
            var ads = await MobileOfferController.Showing(_db, OfferKind.Ad).Select(MobileOfferController.Row).ToListAsync();
            var ticket = Guid.NewGuid();
            _cache.Set(Ticket(ticket), DateTime.UtcNow, TimeSpan.FromMinutes(10));
            // With network ads on, the app plays its AdMob ad and may have none of the admin's own to show beside it.
            return Ok(new { ticket, seconds = Rewards.AdSeconds, coins = s.CoinsPerAd, ad = ads.Count == 0 ? null : ads[Random.Shared.Next(ads.Count)].View() });
        }

        [HttpPost("ad/{ticket}")]
        public async Task<IActionResult> FinishAd(Guid ticket)
        {
            // A second of slack for the time the first answer needs to reach the phone.
            if (!_cache.TryGetValue(Ticket(ticket), out DateTime started) || DateTime.UtcNow - started < TimeSpan.FromSeconds(Rewards.AdSeconds - 1))
                return BadRequest(new { message = "Please watch the whole ad to get your coins." });
            var s = await Rewards.Settings(_db);
            if (!s.IsOn) return Off();
            await using var tx = await _db.Database.BeginTransactionAsync();
            await Rewards.Lock(_db, UserId);
            var id = $"ad:{ticket}";
            if (await _db.CoinEntries.AnyAsync(c => c.Id == id)) return Conflict(new { message = "You already have the coins for this ad." });
            if (await Rewards.AdsLeft(_db, s, UserId) == 0) return NoMoreAds();
            Rewards.Add(_db, id, UserId, s.CoinsPerAd, CoinKind.Ad);
            await _db.SaveChangesAsync();
            await tx.CommitAsync();
            return Ok(new { coins = s.CoinsPerAd });
        }

        private string Ticket(Guid id) => $"ad:{UserId}:{id}";
        private IActionResult Off() => Conflict(new { message = "Rewards are paused right now." });
        private IActionResult NoMoreAds() => Conflict(new { message = "That's all the ads for today. Come back tomorrow." });
    }

    public class RewardSettingsRequest : IValidatableObject
    {
        [Required] public bool? On { get; set; }
        [Required, Range(1, 1000, ErrorMessage = "Coins for ₹1 must be from 1 to 1000.")] public int? CoinsPerRupee { get; set; }
        [Required, Range(0, 100, ErrorMessage = "The discount limit must be from 0 to 100%.")] public int? MaxDiscountPercent { get; set; }
        [Required, Range(0, 1000, ErrorMessage = "Coins per ₹100 must be from 0 to 1000.")] public int? CoinsPer100Rupees { get; set; }
        [Required, Range(0, 1000, ErrorMessage = "Coins per ad must be from 0 to 1000.")] public int? CoinsPerAd { get; set; }
        [Required, Range(0, 20, ErrorMessage = "Ads a day must be from 0 to 20.")] public int? AdsPerDay { get; set; }
        [Required] public List<int>? Prizes { get; set; }

        public IEnumerable<ValidationResult> Validate(ValidationContext context)
        {
            if (Prizes is { Count: < 2 or > 8 } || Prizes?.Any(p => p < 1 || p > 10000) == true)
                yield return new ValidationResult("Enter 2 to 8 prizes, each from 1 to 10000 coins.", new[] { nameof(Prizes) });
        }
    }

    [ApiController, Route("api/mobile/admin/rewards"), MobileAuthorize(Roles = "Admin")]
    public class MobileRewardAdminController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobileRewardAdminController(ApplicationDbContext db) { _db = db; }

        [HttpGet]
        public async Task<IActionResult> Get()
        {
            var s = await Rewards.Settings(_db);
            return Ok(new
            {
                on = s.IsOn, s.CoinsPerRupee, s.MaxDiscountPercent, s.CoinsPer100Rupees, s.CoinsPerAd, s.AdsPerDay, prizes = s.Prizes(), s.CoinsPerDonatedPiece,
                // Coins customers hold now: what the platform may still have to pay for.
                outstanding = await _db.CoinEntries.SumAsync(c => (int?)c.Coins) ?? 0,
            });
        }

        [HttpPost]
        public async Task<IActionResult> Save(RewardSettingsRequest input)
        {
            var s = await _db.RewardSettings.SingleOrDefaultAsync();
            if (s == null) _db.RewardSettings.Add(s = new RewardSettings());
            s.IsOn = input.On!.Value;
            s.CoinsPerRupee = input.CoinsPerRupee!.Value;
            s.MaxDiscountPercent = input.MaxDiscountPercent!.Value;
            s.CoinsPer100Rupees = input.CoinsPer100Rupees!.Value;
            s.CoinsPerAd = input.CoinsPerAd!.Value;
            s.AdsPerDay = input.AdsPerDay!.Value;
            s.SpinPrizes = string.Join(',', input.Prizes!);
            await _db.SaveChangesAsync();
            return await Get();
        }
    }
}
