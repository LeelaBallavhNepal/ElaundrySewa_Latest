using ELaundry.Web.Core;
using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using System.Text.Json;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>What a laundry's wallet allows right now.</summary>
    /// <param name="Fee">The least one order costs the laundry: the platform fee plus its own fee. A margin adds to it.</param>
    /// <param name="Need">Set when an order was refused: what that order needed.</param>
    public record WalletState(bool On, decimal Balance, decimal Fee, decimal? Need = null)
    {
        /// <summary>A laundry gets new orders only while it can pay the fee for one.</summary>
        public bool CanTakeOrders => !On || Balance >= Fee;
        public int? OrdersLeft => On && Fee > 0 ? (int)Math.Floor(Balance / Fee) : null;
        public string LowMessage => Need is decimal need && need > Fee
            ? $"Your fee wallet has {Rupees(Balance)}. This order needs {Rupees(need)} (fees and margin). Top up or use your coins to take it."
            : $"Your fee wallet has {Rupees(Balance)}. Each order costs {Rupees(Fee)}. Top up or use your coins to get new orders.";
        public static string Rupees(decimal v) => "₹" + v.ToString(v == Math.Floor(v) ? "0" : "0.00");
    }

    /// <summary>One amount an order takes from the wallet. <paramref name="Key"/> + the order id is the entry's id.</summary>
    public record WalletCharge(string Key, decimal Amount, WalletKind Kind);

    /// <summary>
    /// The laundry's prepaid wallet. A cash order is paid to the laundry, so what it owes for the order comes from the
    /// wallet when it takes the order: the customer's platform fee, its own laundry fee and the platform's margin.
    /// Orders paid online already went to the platform, which keeps those before paying the laundry its share.
    /// </summary>
    public static class VendorWallet
    {
        /// <summary>The wallet entries an order can make, and the ids of their returns.</summary>
        private static readonly (string Key, string Back)[] OrderCharges = [("fee", "feeback"), ("vfee", "vfeeback"), ("margin", "marginback")];

        public static async Task<VendorWalletSettings> Settings(ApplicationDbContext db) =>
            await db.VendorWalletSettings.AsNoTracking().SingleOrDefaultAsync() ?? new VendorWalletSettings();

        public static async Task<decimal> Balance(ApplicationDbContext db, string laundryId) =>
            await db.WalletEntries.Where(e => e.LaundryId == laundryId).SumAsync(e => (decimal?)e.Amount) ?? 0;

        public static async Task<WalletState> State(ApplicationDbContext db, MobileOptions options, string laundryId)
        {
            var fees = await db.CurrentSettings(options);
            return new((await Settings(db)).IsOn, await Balance(db, laundryId), (decimal)(fees.PlatformFee + fees.VendorFee));
        }

        /// <summary>What a cash order costs the laundry's wallet. Online orders cost it nothing.</summary>
        public static WalletCharge[] ChargesFor(Orders order, double vendorFee, double marginPercent)
        {
            if (!AppPayments.IsCash(order.PaymentMethod)) return [];
            var margin = OrderMoney.Of(order.Amount + order.Discount, order.PlatformFee, order.DeliveryFee, marginPercent, vendorFee).Margin;
            return
            [
                new("fee", (decimal)order.PlatformFee, WalletKind.OrderFee),
                new("vfee", (decimal)vendorFee, WalletKind.LaundryFee),
                new("margin", (decimal)margin, WalletKind.MarginTaken),
            ];
        }

        /// <summary>
        /// Takes what an order costs if the wallet can pay it all, under the same lock as coins so two orders at once can't
        /// both use the last rupees. Needs an open transaction; the caller saves. False means the wallet is too low.
        /// </summary>
        public static async Task<(bool Ok, WalletState State)> Charge(ApplicationDbContext db, MobileOptions options, string laundryId, Guid orderId, IReadOnlyList<WalletCharge> charges)
        {
            var settings = await Settings(db);
            if (!settings.IsOn) return (true, new WalletState(false, 0, 0));
            await Rewards.Lock(db, laundryId);
            var state = await State(db, options, laundryId);
            var total = charges.Sum(c => Math.Max(0, c.Amount));
            if (state.Balance < Math.Max(total, state.Fee)) return (false, state with { Need = total });
            foreach (var c in charges.Where(c => c.Amount > 0))
                Add(db, $"{c.Key}:{orderId}", laundryId, -Math.Round(c.Amount, 2), c.Kind, orderId);
            return (true, state);
        }

        /// <summary>Gives back, once, what the wallet paid for an order the laundry took and that was then cancelled. The caller saves.</summary>
        public static async Task ReturnFee(ApplicationDbContext db, Guid orderId)
        {
            foreach (var (key, back) in OrderCharges)
            {
                var paid = await db.WalletEntries.AsNoTracking().SingleOrDefaultAsync(e => e.Id == $"{key}:{orderId}");
                if (paid != null && !await db.WalletEntries.AnyAsync(e => e.Id == $"{back}:{orderId}"))
                    Add(db, $"{back}:{orderId}", paid.LaundryId, -paid.Amount, WalletKind.FeeReturned, orderId);
            }
        }

        /// <summary>
        /// Coins are eLaundrySewa's discount, not the laundry's: on a cash order the customer hands over that much less,
        /// so the same amount goes into the laundry's wallet once the order is delivered. Online orders already include it.
        /// The caller saves.
        /// </summary>
        public static async Task RepayCoins(ApplicationDbContext db, Guid orderId)
        {
            var o = await db.Orders.AsNoTracking().Where(x => x.Id == orderId).Select(x => new { x.ServicerId, x.PaymentMethod, x.Discount }).SingleAsync();
            if (o.ServicerId == null || o.Discount <= 0 || !AppPayments.IsCash(o.PaymentMethod) || await db.WalletEntries.AnyAsync(e => e.Id == $"coins-back:{orderId}")) return;
            Add(db, $"coins-back:{orderId}", o.ServicerId, Math.Round((decimal)o.Discount, 2), WalletKind.CoinsRepaid, orderId);
        }

        public static void Add(ApplicationDbContext db, string id, string laundryId, decimal amount, WalletKind kind, Guid? orderId = null, string? note = null, string? by = null) =>
            db.WalletEntries.Add(new WalletEntry { Id = id, LaundryId = laundryId, Amount = amount, Kind = kind, OrderId = orderId, Note = note, ByUserId = by, At = DateTime.Now });

        public static async Task<int> CoinRupeesToday(ApplicationDbContext db, string laundryId) =>
            (int)(await db.WalletEntries.Where(e => e.LaundryId == laundryId && e.Kind == WalletKind.FromCoins && e.At >= DateTime.Today)
                .SumAsync(e => (decimal?)e.Amount) ?? 0);

        /// <summary>Whole rupees the laundry can get from its coins now: limited by its coins and by the daily cap.</summary>
        public static int CoinRupeesAvailable(VendorWalletSettings s, int coins, int usedToday) =>
            Math.Max(0, Math.Min(coins / s.CoinsPerRupee, s.MaxCoinRupeesPerDay - usedToday));

        public static object View(WalletEntry e) => new
        {
            e.Id, amount = e.Amount, kind = e.Kind.ToString(), e.At, e.Note,
            order = e.OrderId == null ? null : OrderView.Number(e.OrderId.Value),
        };
    }

    public class TopUpRequest
    {
        [Required] public int? Amount { get; set; }
    }

    public class ConvertCoinsRequest
    {
        [Required, Range(1, 100000, ErrorMessage = "Choose at least ₹1.")] public int? Rupees { get; set; }
    }

    /// <summary>A laundry's own fee wallet and coins.</summary>
    [Route("api/mobile/shop/wallet")]
    public class MobileVendorWalletController : LaundryController
    {
        private readonly RazorpayApi _razorpay;
        private readonly ILogger<MobileVendorWalletController> _logger;

        public MobileVendorWalletController(ApplicationDbContext db, IOptions<MobileOptions> options, RazorpayApi razorpay, ILogger<MobileVendorWalletController> logger)
            : base(db, options)
        {
            _razorpay = razorpay;
            _logger = logger;
        }

        [HttpGet]
        public async Task<IActionResult> Get()
        {
            // A top-up paid in the browser counts even if the app was closed before it could say so.
            foreach (var waiting in await Db.WalletTopUps.Where(t => t.LaundryId == UserId && t.Status == TopUpStatus.Waiting && t.CreatedAt > DateTime.Now.AddDays(-2))
                         .OrderByDescending(t => t.CreatedAt).Take(3).ToListAsync())
                await Check(waiting);

            var s = await VendorWallet.Settings(Db);
            var state = await VendorWallet.State(Db, Options, UserId);
            var coins = await Rewards.Balance(Db, UserId);
            var today = await VendorWallet.CoinRupeesToday(Db, UserId);
            var rewards = await Rewards.Settings(Db);
            var entries = await Db.WalletEntries.AsNoTracking().Where(e => e.LaundryId == UserId).OrderByDescending(e => e.At).Take(50).ToListAsync();
            var shop = await Shops.OwnShop(Db, UserId);
            var month = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1);
            var thisMonth = await Db.WalletEntries.Where(e => e.LaundryId == UserId && e.At >= month).GroupBy(e => e.Kind)
                .Select(g => new { g.Key, Sum = g.Sum(e => e.Amount) }).ToDictionaryAsync(g => g.Key, g => g.Sum);
            var withdrawals = await Db.Withdrawals.AsNoTracking().Where(w => w.LaundryId == UserId).OrderByDescending(w => w.RequestedAt).Take(10).ToListAsync();
            return Ok(new
            {
                on = s.IsOn,
                // Withdrawals: what can be taken out now, where it goes, and the last requests.
                minWithdrawal = s.MinWithdrawal,
                withdrawable = withdrawals.Any(w => w.Status == WithdrawalStatus.Requested) ? 0 : Math.Max(0, Math.Floor(state.Balance)),
                payout = Withdrawals.PayoutView(shop),
                withdrawals = withdrawals.Select(Withdrawals.View),
                month = new
                {
                    earnedOnline = thisMonth.GetValueOrDefault(WalletKind.OnlineEarning),
                    fees = -(thisMonth.GetValueOrDefault(WalletKind.OrderFee) + thisMonth.GetValueOrDefault(WalletKind.LaundryFee) + thisMonth.GetValueOrDefault(WalletKind.MarginTaken)
                        + thisMonth.GetValueOrDefault(WalletKind.FeeReturned)),
                    withdrawn = -(thisMonth.GetValueOrDefault(WalletKind.Withdrawal) + thisMonth.GetValueOrDefault(WalletKind.WithdrawalReturned)),
                },
                balance = state.Balance,
                fee = state.Fee,
                ordersLeft = state.OrdersLeft,
                canTakeOrders = state.CanTakeOrders,
                topUpReady = _razorpay.IsSet,
                s.MinTopUp, s.MaxTopUp,
                coins,
                coinsPerRupee = s.CoinsPerRupee,
                maxCoinRupeesPerDay = s.MaxCoinRupeesPerDay,
                coinRupeesLeftToday = Math.Max(0, s.MaxCoinRupeesPerDay - today),
                coinRupeesNow = VendorWallet.CoinRupeesAvailable(s, coins, today),
                rewardsOn = rewards.IsOn,
                entries = entries.Select(VendorWallet.View),
            });
        }

        /// <summary>Makes a Razorpay order for the laundry to pay with Razorpay's checkout inside the app.</summary>
        [HttpPost("topup")]
        public async Task<IActionResult> TopUp(TopUpRequest input)
        {
            var s = await VendorWallet.Settings(Db);
            if (!s.IsOn) return Conflict(new { message = "The fee wallet isn't in use yet." });
            if (input.Amount < s.MinTopUp || input.Amount > s.MaxTopUp)
                return BadRequest(new { message = $"Add from ₹{s.MinTopUp} to ₹{s.MaxTopUp}." });
            if (!_razorpay.IsSet) return StatusCode(503, new { message = "Online top-ups aren't ready yet. Contact eLaundrySewa." });
            var amount = (decimal)input.Amount!.Value;
            try
            {
                var shop = await Shops.OwnShop(Db, UserId);
                var me = await Db.Users.AsNoTracking().Where(u => u.Id == UserId).Select(u => new { u.Email, u.PhoneNumber }).SingleAsync();
                var paise = RazorpayApi.Paise(amount);
                var order = await _razorpay.CreateOrder(paise, new { purpose = "wallet", laundry = UserId });
                var topUp = new WalletTopUp { Id = order, LaundryId = UserId, Amount = amount, Status = TopUpStatus.Waiting, CreatedAt = DateTime.Now };
                Db.WalletTopUps.Add(topUp);
                await Db.SaveChangesAsync();
                return Ok(new { id = topUp.Id, amount, checkout = _razorpay.Checkout(order, paise, "Fee wallet top-up", shop.Name, me.Email, me.PhoneNumber) });
            }
            catch (Exception e) when (RazorpayApi.IsGatewayProblem(e))
            {
                _logger.LogError(e, "Could not start a wallet top-up for {Laundry}.", UserId);
                return StatusCode(503, new { message = "Couldn't start the payment. Please try again." });
            }
        }

        /// <summary>Asks Razorpay whether the top-up is paid. Safe to call any number of times.</summary>
        [HttpPost("topup/{id}/check")]
        public async Task<IActionResult> CheckTopUp(string id)
        {
            var topUp = await Db.WalletTopUps.SingleOrDefaultAsync(t => t.Id == id && t.LaundryId == UserId);
            if (topUp == null) return NotFound(new { message = "Top-up not found." });
            var known = await Check(topUp);
            return Ok(new { status = topUp.Status.ToString(), checkedNow = known, balance = await VendorWallet.Balance(Db, UserId) });
        }

        /// <summary>False if Razorpay couldn't be asked.</summary>
        private async Task<bool> Check(WalletTopUp topUp)
        {
            if (topUp.Status != TopUpStatus.Waiting) return true;
            try
            {
                string? status;
                var paise = RazorpayApi.Paise(topUp.Amount);
                if (topUp.Id.StartsWith("plink_", StringComparison.Ordinal))
                {
                    // A payment link from an app version before the checkout inside the app.
                    var link = await _razorpay.Get($"payment_links/{topUp.Id}");
                    status = link.GetProperty("status").GetString();
                    if (status == "paid" && link.GetProperty("amount_paid").GetInt64() != paise) status = null;
                }
                else
                {
                    // A Razorpay order never expires by itself; one left unpaid for a day was given up.
                    status = await _razorpay.PaymentFor(topUp.Id, paise) != null ? "paid"
                        : topUp.CreatedAt < DateTime.Now.AddDays(-1) ? "expired" : null;
                }
                if (status == "paid")
                {
                    // One statement, so two checks at the same moment can't both add the money.
                    var now = DateTime.Now;
                    var changed = await Db.WalletTopUps.Where(t => t.Id == topUp.Id && t.Status == TopUpStatus.Waiting)
                        .ExecuteUpdateAsync(u => u.SetProperty(t => t.Status, TopUpStatus.Paid).SetProperty(t => t.PaidAt, now));
                    if (changed == 1)
                    {
                        VendorWallet.Add(Db, $"topup:{topUp.Id}", topUp.LaundryId, topUp.Amount, WalletKind.TopUp, note: "Razorpay");
                        await Db.SaveChangesAsync();
                    }
                    topUp.Status = TopUpStatus.Paid;
                }
                else if (status is "expired" or "cancelled")
                {
                    await Db.WalletTopUps.Where(t => t.Id == topUp.Id && t.Status == TopUpStatus.Waiting)
                        .ExecuteUpdateAsync(u => u.SetProperty(t => t.Status, TopUpStatus.Expired));
                    topUp.Status = TopUpStatus.Expired;
                }
                return true;
            }
            catch (Exception e) when (RazorpayApi.IsGatewayProblem(e))
            {
                _logger.LogWarning(e, "Could not check wallet top-up {TopUp}.", topUp.Id);
                return false;
            }
        }

        /// <summary>Turns coins into wallet money at the admin's rate, up to the daily cap.</summary>
        [HttpPost("convert")]
        public async Task<IActionResult> Convert(ConvertCoinsRequest input)
        {
            var s = await VendorWallet.Settings(Db);
            if (!s.IsOn) return Conflict(new { message = "The fee wallet isn't in use yet." });
            var rupees = input.Rupees!.Value;
            await using var tx = await Db.Database.BeginTransactionAsync();
            await Rewards.Lock(Db, UserId);
            var coins = await Rewards.Balance(Db, UserId);
            var today = await VendorWallet.CoinRupeesToday(Db, UserId);
            if (today + rupees > s.MaxCoinRupeesPerDay)
                return Conflict(new { message = $"You can move up to ₹{s.MaxCoinRupeesPerDay} of coins a day. ₹{Math.Max(0, s.MaxCoinRupeesPerDay - today)} left today.", code = "coin-cap" });
            var cost = rupees * s.CoinsPerRupee;
            if (coins < cost) return Conflict(new { message = $"₹{rupees} needs {cost} coins. You have {coins}.", code = "few-coins" });
            var id = Guid.NewGuid();
            Rewards.Add(Db, $"convert:{id}", UserId, -cost, CoinKind.Converted);
            VendorWallet.Add(Db, $"coins:{id}", UserId, rupees, WalletKind.FromCoins, note: $"{cost} coins");
            await Db.SaveChangesAsync();
            await tx.CommitAsync();
            return await Get();
        }

        /// <summary>Where withdrawals are paid: a UPI id, or a bank account with its IFSC.</summary>
        [HttpPost("payout")]
        public async Task<IActionResult> SavePayout(PayoutRequest input)
        {
            var upi = input.Upi?.Trim();
            var account = input.AccountNumber?.Replace(" ", "");
            var ifsc = input.Ifsc?.Trim().ToUpperInvariant();
            var name = input.AccountName?.Trim();
            var shop = await Shops.OwnShop(Db, UserId);
            // The app shows a saved account masked and sends the number only when it is typed again: left out, it stays.
            if (string.IsNullOrEmpty(account) && !input.RemoveAccount) account = shop.PayoutAccount;
            if (string.IsNullOrEmpty(upi) && string.IsNullOrEmpty(account))
                return BadRequest(new { message = "Enter a UPI id or a bank account." });
            if (!string.IsNullOrEmpty(account) && (string.IsNullOrEmpty(ifsc) || string.IsNullOrEmpty(name)))
                return BadRequest(new { message = "A bank account needs the account holder's name and the IFSC." });
            shop.PayoutUpi = string.IsNullOrEmpty(upi) ? null : upi;
            shop.PayoutAccount = string.IsNullOrEmpty(account) ? null : account;
            shop.PayoutIfsc = shop.PayoutAccount == null ? null : ifsc;
            shop.PayoutName = string.IsNullOrEmpty(name) ? null : name;
            await Db.SaveChangesAsync();
            return await Get();
        }

        /// <summary>
        /// Asks for wallet money to be paid out. It leaves the wallet at once, under the wallet's lock, so it can't be
        /// spent on fees too; the admin pays it and marks it paid, or turns it down and it comes back.
        /// </summary>
        [HttpPost("withdraw")]
        public async Task<IActionResult> Withdraw(WithdrawRequest input, [FromServices] Notifier notify)
        {
            var s = await VendorWallet.Settings(Db);
            var amount = input.Amount!.Value;
            var shop = await Shops.OwnShop(Db, UserId);
            if (shop.PayoutUpi == null && shop.PayoutAccount == null)
                return Conflict(new { message = "Add your UPI id or bank account first.", code = "no-payout" });
            if (amount < s.MinWithdrawal) return BadRequest(new { message = $"You can withdraw ₹{s.MinWithdrawal} or more." });
            await using var tx = await Db.Database.BeginTransactionAsync();
            await Rewards.Lock(Db, UserId);
            if (await Db.Withdrawals.AnyAsync(w => w.LaundryId == UserId && w.Status == WithdrawalStatus.Requested))
                return Conflict(new { message = "You already asked for a withdrawal. Wait until it is paid.", code = "withdrawal-open" });
            var balance = await VendorWallet.Balance(Db, UserId);
            if (amount > balance) return Conflict(new { message = $"Your wallet has {WalletState.Rupees(balance)}.", code = "too-much" });
            var w = new Withdrawal
            {
                Id = Guid.NewGuid(), LaundryId = UserId, Amount = amount, Status = WithdrawalStatus.Requested, RequestedAt = DateTime.Now,
                Upi = shop.PayoutUpi, AccountName = shop.PayoutName, AccountNumber = shop.PayoutAccount, Ifsc = shop.PayoutIfsc,
            };
            Db.Withdrawals.Add(w);
            VendorWallet.Add(Db, $"withdraw:{w.Id}", UserId, -amount, WalletKind.Withdrawal, note: Withdrawals.Destination(w));
            await Db.SaveChangesAsync();
            await tx.CommitAsync();
            await notify.ToAdmins(Db, "Withdrawal to pay 🏦", $"{shop.Name} asked for {WalletState.Rupees(amount)}.", "withdrawals");
            return await Get();
        }
    }

    public class PayoutRequest
    {
        [RegularExpression(@"^\s*[\w.\-]{2,256}@[A-Za-z][A-Za-z0-9]{1,64}\s*$", ErrorMessage = "Enter a UPI id like name@bank.")]
        public string? Upi { get; set; }
        [StringLength(100)] public string? AccountName { get; set; }
        [RegularExpression(@"^[0-9 ]{9,22}$", ErrorMessage = "Enter the account number: 9 to 18 digits.")]
        public string? AccountNumber { get; set; }
        [RegularExpression(@"^\s*[A-Za-z]{4}0[A-Za-z0-9]{6}\s*$", ErrorMessage = "Enter the 11-letter IFSC, like SBIN0001234.")]
        public string? Ifsc { get; set; }
        /// <summary>Removes the saved bank account; otherwise an empty account number keeps it.</summary>
        public bool RemoveAccount { get; set; }
    }

    public class WithdrawRequest
    {
        [Required, Range(1, 1000000, ErrorMessage = "Enter an amount.")] public int? Amount { get; set; }
    }

    public class WithdrawalDecision
    {
        /// <summary>The UTR of the payment, or why it was turned down.</summary>
        [Required, StringLength(200, MinimumLength = 3, ErrorMessage = "Enter the payment reference (UTR), or a reason.")] public string Reference { get; set; } = "";
    }

    public static class Withdrawals
    {
        /// <summary>The last 4 digits are enough for the laundry to recognise its account.</summary>
        public static string? Masked(string? account) => account == null ? null : "•••• " + account[^Math.Min(4, account.Length)..];

        public static string Destination(Withdrawal w) => w.Upi != null && w.AccountNumber == null ? $"UPI {w.Upi}" : $"A/c {Masked(w.AccountNumber)}";

        public static object? PayoutView(Shop shop) => shop.PayoutUpi == null && shop.PayoutAccount == null ? null : new
        {
            upi = shop.PayoutUpi, name = shop.PayoutName, account = Masked(shop.PayoutAccount), ifsc = shop.PayoutIfsc,
        };

        public static object View(Withdrawal w) => new
        {
            w.Id, amount = w.Amount, status = w.Status.ToString(), w.RequestedAt, w.DecidedAt, w.Reference, to = Destination(w),
        };
    }

    public class VendorWalletSettingsRequest
    {
        [Required] public bool? On { get; set; }
        [Required, Range(1, 100000, ErrorMessage = "Coins for ₹1 must be from 1 to 100000.")] public int? CoinsPerRupee { get; set; }
        [Required, Range(0, 1000, ErrorMessage = "The daily limit must be from ₹0 to ₹1000.")] public int? MaxCoinRupeesPerDay { get; set; }
        [Required, Range(1, 100000, ErrorMessage = "The smallest top-up must be from ₹1 to ₹100000.")] public int? MinTopUp { get; set; }
        [Required, Range(1, 100000, ErrorMessage = "The largest top-up must be from ₹1 to ₹100000.")] public int? MaxTopUp { get; set; }
        [Range(1, 100000, ErrorMessage = "The smallest withdrawal must be from ₹1 to ₹100000.")] public int? MinWithdrawal { get; set; }
    }

    public class WalletAdjustRequest
    {
        [Required] public string LaundryId { get; set; } = "";
        [Required, Range(-100000, 100000)] public decimal? Amount { get; set; }
        [Required, StringLength(200, MinimumLength = 2, ErrorMessage = "Say what it is for.")] public string Note { get; set; } = "";
    }

    public class RouteAccountRequest
    {
        /// <summary>Razorpay's linked account id. Empty removes it.</summary>
        [RegularExpression(@"^acc_[A-Za-z0-9]{6,30}$", ErrorMessage = "Enter the linked account id from Razorpay, starting with acc_.")]
        public string? Account { get; set; }
    }

    /// <summary>The admin's view of laundry wallets, coin rules and payments shared through Route.</summary>
    [ApiController, Route("api/mobile/admin/wallet"), MobileAuthorize(Roles = "Admin")]
    public class MobileWalletAdminController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly MobileOptions _options;
        private readonly IConfiguration _config;

        public MobileWalletAdminController(ApplicationDbContext db, IOptions<MobileOptions> options, IConfiguration config)
        {
            _db = db; _options = options.Value; _config = config;
        }

        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        [HttpGet("settings")]
        public async Task<IActionResult> Settings()
        {
            var s = await VendorWallet.Settings(_db);
            var month = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1);
            return Ok(new
            {
                on = s.IsOn, s.CoinsPerRupee, s.MaxCoinRupeesPerDay, s.MinTopUp, s.MaxTopUp, s.MinWithdrawal, s.UpdatedOn,
                withdrawalsWaiting = await _db.Withdrawals.CountAsync(w => w.Status == WithdrawalStatus.Requested),
                fee = (await _db.CurrentSettings(_options)).PlatformFee,
                // Money laundries have paid in and not used yet.
                held = await _db.WalletEntries.SumAsync(e => (decimal?)e.Amount) ?? 0,
                feesThisMonth = -(await _db.WalletEntries.Where(e => e.At >= month && (e.Kind == WalletKind.OrderFee || e.Kind == WalletKind.LaundryFee || e.Kind == WalletKind.MarginTaken || e.Kind == WalletKind.FeeReturned))
                    .SumAsync(e => (decimal?)e.Amount) ?? 0),
                routeOn = RouteTransfers.IsOn(_config),
            });
        }

        [HttpPost("settings")]
        public async Task<IActionResult> SaveSettings(VendorWalletSettingsRequest input)
        {
            if (input.MinTopUp > input.MaxTopUp) return BadRequest(new { message = "The smallest top-up can't be more than the largest." });
            var s = await _db.VendorWalletSettings.SingleOrDefaultAsync();
            if (s == null) _db.VendorWalletSettings.Add(s = new VendorWalletSettings());
            s.IsOn = input.On!.Value;
            s.CoinsPerRupee = input.CoinsPerRupee!.Value;
            s.MaxCoinRupeesPerDay = input.MaxCoinRupeesPerDay!.Value;
            s.MinTopUp = input.MinTopUp!.Value;
            s.MaxTopUp = input.MaxTopUp!.Value;
            if (input.MinWithdrawal != null) s.MinWithdrawal = input.MinWithdrawal.Value;
            s.UpdatedOn = DateTime.Now;
            s.UpdatedBy = UserId;
            // Which shops customers see reads the fee from the database, so it must be saved there.
            if (s.IsOn && !await _db.PlatformSettings.AnyAsync())
                _db.PlatformSettings.Add(new PlatformSettings { PlatformFee = _options.PlatformFee, DeliveryFee = _options.DeliveryFee, UpdatedOn = DateTime.Now, UpdatedBy = UserId });
            await _db.SaveChangesAsync();
            return await Settings();
        }

        /// <summary>Wallet changes, newest first, for one laundry or all.</summary>
        [HttpGet("entries")]
        public async Task<IActionResult> Entries(string? laundry = null, string? kind = null)
        {
            var query = _db.WalletEntries.AsNoTracking();
            if (!string.IsNullOrEmpty(laundry)) query = query.Where(e => e.LaundryId == laundry);
            if (Enum.TryParse<WalletKind>(kind, out var k)) query = query.Where(e => e.Kind == k);
            var entries = await query.OrderByDescending(e => e.At).Take(200).ToListAsync();
            var names = await Names(entries.Select(e => e.LaundryId));
            return Ok(entries.Select(e =>
            {
                var view = (object)new { e.Id, amount = e.Amount, kind = e.Kind.ToString(), e.At, e.Note, laundryId = e.LaundryId, laundry = names.GetValueOrDefault(e.LaundryId, "Removed account"),
                    order = e.OrderId == null ? null : OrderView.Number(e.OrderId.Value) };
                return view;
            }));
        }

        /// <summary>Every laundry's balance, lowest first.</summary>
        [HttpGet("balances")]
        public async Task<IActionResult> Balances()
        {
            var laundries = await ClientList.Query(_db, laundry: true).Where(u => u.IsActive).Select(u => u.Id).ToListAsync();
            var balances = await _db.WalletEntries.Where(e => laundries.Contains(e.LaundryId)).GroupBy(e => e.LaundryId)
                .Select(g => new { g.Key, Balance = g.Sum(e => e.Amount) }).ToDictionaryAsync(g => g.Key, g => g.Balance);
            var names = await Names(laundries);
            var shops = await _db.Shops.AsNoTracking().Where(s => laundries.Contains(s.LaundryId)).ToDictionaryAsync(s => s.LaundryId, s => s.RouteAccountId);
            return Ok(laundries.Select(id => new { id, name = names[id], balance = balances.GetValueOrDefault(id), routeAccount = shops.GetValueOrDefault(id) })
                .OrderBy(l => l.balance).ThenBy(l => l.name));
        }

        /// <summary>Adds or takes money by hand, for example cash paid at the office. Kept in the history with who did it.</summary>
        [HttpPost("adjust")]
        public async Task<IActionResult> Adjust(WalletAdjustRequest input)
        {
            if (input.Amount == 0) return BadRequest(new { message = "Enter an amount other than 0." });
            if (!await ClientList.Query(_db, laundry: true).AnyAsync(u => u.Id == input.LaundryId)) return NotFound(new { message = "Laundry not found." });
            VendorWallet.Add(_db, $"adjust:{Guid.NewGuid()}", input.LaundryId, Math.Round(input.Amount!.Value, 2), WalletKind.Adjustment, note: input.Note.Trim(), by: UserId);
            await _db.SaveChangesAsync();
            return Ok(new { balance = await VendorWallet.Balance(_db, input.LaundryId) });
        }

        /// <summary>Sets the laundry's Razorpay linked account, so its share of online payments can be sent to it.</summary>
        [HttpPost("route/{laundryId}")]
        public async Task<IActionResult> SetRouteAccount(string laundryId, RouteAccountRequest input)
        {
            if (!await ClientList.Query(_db, laundry: true).AnyAsync(u => u.Id == laundryId)) return NotFound(new { message = "Laundry not found." });
            var shop = await Shops.OwnShop(_db, laundryId);
            shop.RouteAccountId = string.IsNullOrWhiteSpace(input.Account) ? null : input.Account.Trim();
            await _db.SaveChangesAsync();
            return Ok(new { routeAccount = shop.RouteAccountId });
        }

        [HttpGet("transfers")]
        public async Task<IActionResult> Transfers()
        {
            var list = await _db.RouteTransfers.AsNoTracking().OrderBy(t => t.Status == TransferStatus.Sent).ThenByDescending(t => t.CreatedAt).Take(200).ToListAsync();
            var names = await Names(list.Select(t => t.LaundryId));
            var accounts = await _db.Shops.AsNoTracking().Where(s => list.Select(t => t.LaundryId).Contains(s.LaundryId)).ToDictionaryAsync(s => s.LaundryId, s => s.RouteAccountId);
            return Ok(new
            {
                on = RouteTransfers.IsOn(_config),
                transfers = list.Select(t => new
                {
                    order = OrderView.Number(t.OrderId), orderId = t.OrderId, laundry = names.GetValueOrDefault(t.LaundryId, "Removed account"),
                    amount = t.Amount, status = t.Status.ToString(), t.Error, t.CreatedAt, t.SentAt,
                    account = t.AccountId ?? accounts.GetValueOrDefault(t.LaundryId),
                }),
            });
        }

        /// <summary>Withdrawals, those still to pay first. Full account numbers are shown here only, for paying.</summary>
        [HttpGet("withdrawals")]
        public async Task<IActionResult> WithdrawalList()
        {
            var list = await _db.Withdrawals.AsNoTracking().OrderBy(w => w.Status != WithdrawalStatus.Requested).ThenByDescending(w => w.RequestedAt).Take(200).ToListAsync();
            var names = await Names(list.Select(w => w.LaundryId));
            return Ok(list.Select(w => new
            {
                w.Id, laundry = names.GetValueOrDefault(w.LaundryId, "Removed account"), laundryId = w.LaundryId, amount = w.Amount,
                status = w.Status.ToString(), w.Upi, w.AccountName, w.AccountNumber, w.Ifsc, w.RequestedAt, w.DecidedAt, w.Reference,
            }));
        }

        [HttpPost("withdrawals/{id:guid}/paid")]
        public Task<IActionResult> MarkPaid(Guid id, WithdrawalDecision input, [FromServices] Notifier notify) => Decide(id, input, WithdrawalStatus.Paid, notify);

        [HttpPost("withdrawals/{id:guid}/reject")]
        public Task<IActionResult> Reject(Guid id, WithdrawalDecision input, [FromServices] Notifier notify) => Decide(id, input, WithdrawalStatus.Rejected, notify);

        /// <summary>Paid, or turned down and the money put back. Only a request still open can be decided, once.</summary>
        private async Task<IActionResult> Decide(Guid id, WithdrawalDecision input, WithdrawalStatus to, Notifier notify)
        {
            await using var tx = await _db.Database.BeginTransactionAsync();
            var changed = await _db.Withdrawals.Where(w => w.Id == id && w.Status == WithdrawalStatus.Requested)
                .ExecuteUpdateAsync(u => u.SetProperty(w => w.Status, to).SetProperty(w => w.DecidedAt, DateTime.Now)
                    .SetProperty(w => w.DecidedBy, UserId).SetProperty(w => w.Reference, input.Reference.Trim()));
            if (changed != 1) return Conflict(new { message = "This withdrawal was already decided." });
            var w = await _db.Withdrawals.AsNoTracking().SingleAsync(x => x.Id == id);
            if (to == WithdrawalStatus.Rejected)
                VendorWallet.Add(_db, $"withdrawback:{id}", w.LaundryId, w.Amount, WalletKind.WithdrawalReturned, note: w.Reference, by: UserId);
            await _db.SaveChangesAsync();
            await tx.CommitAsync();
            await notify.WithdrawalDecided(_db, w);
            return await WithdrawalList();
        }

        [HttpPost("transfers/{orderId}/retry")]
        public async Task<IActionResult> Retry(Guid orderId)
        {
            var changed = await _db.RouteTransfers.Where(t => t.OrderId == orderId && t.Status == TransferStatus.Failed)
                .ExecuteUpdateAsync(u => u.SetProperty(t => t.Status, TransferStatus.Waiting).SetProperty(t => t.Attempts, 0).SetProperty(t => t.Error, (string?)null));
            return changed == 1 ? NoContent() : Conflict(new { message = "Only a failed transfer can be tried again." });
        }

        private async Task<Dictionary<string, string>> Names(IEnumerable<string> ids)
        {
            var list = ids.Distinct().ToList();
            return await _db.Users.AsNoTracking().Where(u => list.Contains(u.Id))
                .Select(u => new { u.Id, Name = _db.Shops.Where(s => s.LaundryId == u.Id).Select(s => s.Name).FirstOrDefault() ?? u.FirstName + " " + u.LastName })
                .ToDictionaryAsync(u => u.Id, u => u.Name);
        }
    }

    /// <summary>
    /// Razorpay Route: for orders paid online, the laundry's share goes from the platform's Razorpay account straight to
    /// the laundry's linked account when the order is delivered, and the platform keeps its fee and margin.
    /// App orders are paid to the laundry in cash, so they need no transfer.
    /// </summary>
    public static class RouteTransfers
    {
        public const int MaxAttempts = 5;

        public static bool IsOn(IConfiguration config) => config.GetValue<bool>("Razorpay:Route:Enabled");

        /// <summary>Notes a transfer for a delivered order paid online. The caller saves.</summary>
        public static async Task Queue(ApplicationDbContext db, Guid orderId)
        {
            var order = await db.Orders.AsNoTracking().SingleAsync(o => o.Id == orderId);
            if (AppPayments.IsCash(order.PaymentMethod) || order.ServicerId == null) return;
            var id = orderId.ToString();
            var paymentId = await db.OrderDetail.Where(d => d.OrderDetailId == id && d.IsSuccess && d.PaymentId != null)
                .OrderByDescending(d => d.CreatedDate).Select(d => d.PaymentId).FirstOrDefaultAsync();
            if (paymentId == null || await db.RouteTransfers.AnyAsync(t => t.OrderId == orderId)) return;
            var share = OrderMoney.Of(order).Earnings;
            if (share <= 0) return;
            // Without a Route account the share goes into the laundry's wallet, to withdraw to its bank or UPI.
            if (await db.Shops.Where(s => s.LaundryId == order.ServicerId).Select(s => s.RouteAccountId).SingleOrDefaultAsync() == null)
            {
                if (!await db.WalletEntries.AnyAsync(e => e.Id == $"earn:{orderId}"))
                    VendorWallet.Add(db, $"earn:{orderId}", order.ServicerId, Math.Round((decimal)share, 2), WalletKind.OnlineEarning, orderId);
                return;
            }
            db.RouteTransfers.Add(new RouteTransfer
            {
                OrderId = orderId, LaundryId = order.ServicerId, PaymentId = paymentId, Amount = Math.Round((decimal)share, 2),
                Status = TransferStatus.Waiting, CreatedAt = DateTime.Now,
            });
        }

        /// <summary>Sends one waiting transfer. Checks Razorpay first, so a transfer whose answer was lost is never sent twice.</summary>
        public static async Task Send(ApplicationDbContext db, RazorpayApi razorpay, RouteTransfer t, ILogger logger)
        {
            var account = await db.Shops.Where(s => s.LaundryId == t.LaundryId).Select(s => s.RouteAccountId).SingleOrDefaultAsync();
            if (account == null) return; // waits for the admin to set it
            t.AccountId = account;
            t.Attempts++;
            try
            {
                var existing = await razorpay.Get($"payments/{t.PaymentId}/transfers");
                var sent = existing.GetProperty("items").EnumerateArray()
                    .FirstOrDefault(x => x.TryGetProperty("notes", out var n) && n.ValueKind == JsonValueKind.Object
                        && n.TryGetProperty("order", out var o) && o.GetString() == t.OrderId.ToString());
                if (sent.ValueKind == JsonValueKind.Undefined)
                {
                    var made = await razorpay.Post($"payments/{t.PaymentId}/transfers", new
                    {
                        transfers = new[]
                        {
                            new { account, amount = RazorpayApi.Paise(t.Amount), currency = "INR", notes = new { order = t.OrderId.ToString(), number = OrderView.Number(t.OrderId) }, on_hold = false },
                        },
                    });
                    sent = made.GetProperty("items")[0];
                }
                t.TransferId = sent.GetProperty("id").GetString();
                t.Status = TransferStatus.Sent;
                t.SentAt = DateTime.Now;
                t.Error = null;
            }
            catch (Exception e) when (RazorpayApi.IsGatewayProblem(e))
            {
                logger.LogWarning(e, "Route transfer for order {Order} failed (try {Attempt}).", t.OrderId, t.Attempts);
                t.Error = e.Message.Length > 300 ? e.Message[..300] : e.Message;
                if (t.Attempts >= MaxAttempts) t.Status = TransferStatus.Failed;
            }
            await db.SaveChangesAsync();
        }
    }

    /// <summary>Sends waiting Route transfers every so often while Route is turned on.</summary>
    public class RouteSender : BackgroundService
    {
        private readonly IServiceScopeFactory _scopes;
        private readonly IConfiguration _config;
        private readonly ILogger<RouteSender> _logger;

        public RouteSender(IServiceScopeFactory scopes, IConfiguration config, ILogger<RouteSender> logger)
        {
            _scopes = scopes; _config = config; _logger = logger;
        }

        protected override async Task ExecuteAsync(CancellationToken stop)
        {
            var every = TimeSpan.FromSeconds(Math.Max(1, _config.GetValue("Razorpay:Route:IntervalSeconds", 60)));
            while (!stop.IsCancellationRequested)
            {
                try
                {
                    if (RouteTransfers.IsOn(_config)) await SendWaiting();
                }
                catch (Exception e)
                {
                    _logger.LogError(e, "Route transfers could not be sent.");
                }
                try { await Task.Delay(every, stop); } catch (TaskCanceledException) { }
            }
        }

        private async Task SendWaiting()
        {
            using var scope = _scopes.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
            var razorpay = scope.ServiceProvider.GetRequiredService<RazorpayApi>();
            if (!razorpay.IsSet) return;
            var waiting = await db.RouteTransfers.Where(t => t.Status == TransferStatus.Waiting).OrderBy(t => t.CreatedAt).Take(20).ToListAsync();
            foreach (var t in waiting) await RouteTransfers.Send(db, razorpay, t, _logger);
        }
    }
}
