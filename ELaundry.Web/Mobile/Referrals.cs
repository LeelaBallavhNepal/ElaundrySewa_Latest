using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using System.Security.Cryptography;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>
    /// Refer a friend. Each customer has a short code to share. A friend who joins with it, before their first order,
    /// is linked to them; when that friend's first order is delivered, both get coins. Nothing is given for sign-ups alone,
    /// so made-up accounts earn nothing.
    /// </summary>
    public static class Referrals
    {
        /// <summary>No 0/O or 1/I, so a code read out loud or typed from a message comes out right.</summary>
        private const string Letters = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

        public static string Clean(string? code) => new((code ?? "").Where(char.IsLetterOrDigit).Select(char.ToUpperInvariant).ToArray());

        /// <summary>This customer's code, made the first time it is asked for.</summary>
        public static async Task<string> CodeFor(ApplicationDbContext db, string userId)
        {
            var user = await db.Users.SingleAsync(u => u.Id == userId);
            if (user.ReferralCode != null) return user.ReferralCode;
            for (var attempt = 0; ; attempt++)
            {
                user.ReferralCode = new string(Enumerable.Range(0, 6).Select(_ => Letters[RandomNumberGenerator.GetInt32(Letters.Length)]).ToArray());
                try { await db.SaveChangesAsync(); return user.ReferralCode; }
                catch (DbUpdateException) when (attempt < 5) { } // taken: try another
            }
        }

        public static string? Check(ApplicationUser? owner, string userId) =>
            owner == null ? "We couldn't find that code. Check it with your friend."
            : owner.Id == userId ? "That's your own code. Share it with friends instead."
            : null;

        /// <summary>Links a customer to the friend whose code they used. Null when it worked, otherwise why not. The caller saves.</summary>
        public static async Task<string?> Use(ApplicationDbContext db, ApplicationUser user, string? code)
        {
            code = Clean(code);
            if (code.Length == 0) return "Enter your friend's code.";
            if (user.ReferredById != null) return "You've already used a friend's code.";
            if (await db.Orders.AnyAsync(o => o.User.Id == user.Id)) return "Friend codes are for new customers, before their first order.";
            var owner = await db.Users.SingleOrDefaultAsync(u => u.ReferralCode == code);
            if (Check(owner, user.Id) is string problem) return problem;
            user.ReferredById = owner!.Id;
            return null;
        }

        /// <summary>
        /// When a customer's first order is delivered and they joined with a friend's code, both get their coins.
        /// Runs in the delivery's transaction; the caller saves. Each friend counts once, however often this runs.
        /// </summary>
        public static async Task FirstOrderDelivered(ApplicationDbContext db, Guid orderId)
        {
            var o = await db.Orders.AsNoTracking().Where(o => o.Id == orderId)
                .Select(o => new { UserId = o.User.Id, o.User.ReferredById }).SingleAsync();
            if (o.ReferredById == null) return;
            if (await db.Orders.CountAsync(x => x.User.Id == o.UserId && x.OrderStatus == OrderStatus.Completed) != 1) return;
            var s = await Rewards.Settings(db);
            if (!s.IsOn || !await db.Users.AnyAsync(u => u.Id == o.ReferredById)) return;
            string friendId = FriendEntry(o.UserId), byId = ReferrerEntry(o.UserId);
            if (await db.CoinEntries.AnyAsync(c => c.Id == friendId || c.Id == byId)) return;
            if (s.FriendCoins > 0) Rewards.Add(db, friendId, o.UserId, s.FriendCoins, CoinKind.Referral, orderId);
            if (s.ReferrerCoins > 0) Rewards.Add(db, byId, o.ReferredById, s.ReferrerCoins, CoinKind.Referral, orderId);
        }

        public static string FriendEntry(string friendId) => $"referral:friend:{friendId}";
        public static string ReferrerEntry(string friendId) => $"referral:by:{friendId}";
    }

    public class UseCodeRequest
    {
        [Required, StringLength(20)] public string Code { get; set; } = "";
    }

    [ApiController, Route("api/mobile/referral"), MobileAuthorize]
    public class MobileReferralController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobileReferralController(ApplicationDbContext db) { _db = db; }
        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        [HttpGet]
        public async Task<IActionResult> Get()
        {
            var code = await Referrals.CodeFor(_db, UserId);
            var s = await Rewards.Settings(_db);
            var me = await _db.Users.AsNoTracking().Where(u => u.Id == UserId).Select(u => new { u.ReferredById, u.FirstName }).SingleAsync();
            var friends = _db.Users.Where(u => u.ReferredById == UserId);
            var prefix = Referrals.ReferrerEntry("");
            return Ok(new
            {
                code,
                on = s.IsOn && (s.ReferrerCoins > 0 || s.FriendCoins > 0),
                referrerCoins = s.ReferrerCoins,
                friendCoins = s.FriendCoins,
                joined = await friends.CountAsync(),
                ordered = await _db.CoinEntries.CountAsync(c => c.UserId == UserId && c.Kind == CoinKind.Referral && c.Id.StartsWith(prefix)),
                earned = await _db.CoinEntries.Where(c => c.UserId == UserId && c.Kind == CoinKind.Referral && c.Id.StartsWith(prefix)).SumAsync(c => (int?)c.Coins) ?? 0,
                // Who invited them, and whether they can still enter a friend's code.
                invitedBy = me.ReferredById == null ? null : await _db.Users.Where(u => u.Id == me.ReferredById).Select(u => u.FirstName).SingleOrDefaultAsync(),
                canUseCode = me.ReferredById == null && !await _db.Orders.AnyAsync(o => o.User.Id == UserId),
            });
        }

        [HttpPost("use")]
        public async Task<IActionResult> Use(UseCodeRequest input)
        {
            var user = await _db.Users.SingleAsync(u => u.Id == UserId);
            if (await Referrals.Use(_db, user, input.Code) is string problem) return BadRequest(new { message = problem });
            await _db.SaveChangesAsync();
            return await Get();
        }
    }

    public class ReferralSettingsRequest
    {
        [Required, Range(0, 10000, ErrorMessage = "Coins for the inviter must be from 0 to 10000.")] public int? ReferrerCoins { get; set; }
        [Required, Range(0, 10000, ErrorMessage = "Coins for the friend must be from 0 to 10000.")] public int? FriendCoins { get; set; }
    }

    [ApiController, Route("api/mobile/admin/referrals"), MobileAuthorize(Roles = "Admin")]
    public class MobileReferralAdminController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobileReferralAdminController(ApplicationDbContext db) { _db = db; }

        [HttpGet]
        public async Task<IActionResult> Get()
        {
            var s = await Rewards.Settings(_db);
            var prefix = Referrals.ReferrerEntry("");
            var rewarded = _db.CoinEntries.Where(c => c.Kind == CoinKind.Referral && c.Id.StartsWith(prefix));
            var top = await rewarded.GroupBy(c => c.UserId).Select(g => new { g.Key, Friends = g.Count(), Coins = g.Sum(c => c.Coins) })
                .OrderByDescending(g => g.Friends).Take(10)
                .Join(_db.Users, g => g.Key, u => u.Id, (g, u) => new { name = (u.FirstName + " " + u.LastName).Trim(), friends = g.Friends, coins = g.Coins })
                .ToListAsync();
            return Ok(new
            {
                s.ReferrerCoins, s.FriendCoins,
                joined = await _db.Users.CountAsync(u => u.ReferredById != null),
                ordered = await rewarded.CountAsync(),
                coinsGiven = await _db.CoinEntries.Where(c => c.Kind == CoinKind.Referral).SumAsync(c => (int?)c.Coins) ?? 0,
                top,
            });
        }

        [HttpPost]
        public async Task<IActionResult> Save(ReferralSettingsRequest input)
        {
            var s = await _db.RewardSettings.SingleOrDefaultAsync();
            if (s == null) _db.RewardSettings.Add(s = new RewardSettings());
            s.ReferrerCoins = input.ReferrerCoins!.Value;
            s.FriendCoins = input.FriendCoins!.Value;
            await _db.SaveChangesAsync();
            return await Get();
        }
    }
}
