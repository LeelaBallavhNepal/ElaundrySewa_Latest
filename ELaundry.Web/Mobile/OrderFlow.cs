using ELaundry.Web.Data;
using Microsoft.EntityFrameworkCore;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    public static class OrderFlow
    {
        /// <summary>What a servicer does next, per status.</summary>
        public static readonly IReadOnlyDictionary<OrderStatus, OrderStatus> Next = new Dictionary<OrderStatus, OrderStatus>
        {
            [OrderStatus.ForPickup] = OrderStatus.PickedUp,
            [OrderStatus.PickedUp] = OrderStatus.Washing,
            [OrderStatus.Washing] = OrderStatus.Ready,
            [OrderStatus.Ready] = OrderStatus.InDelivery,
            [OrderStatus.InDelivery] = OrderStatus.Completed,
        };

        /// <summary>Changes the status only if it is still <paramref name="from"/>, so two people can't act on the same step.</summary>
        /// <param name="donated">At pickup: the donated pieces the laundry took. Null takes as many as the customer said.</param>
        public static async Task<bool> Move(ApplicationDbContext db, Guid id, OrderStatus from, OrderStatus to, string userId, int? donated = null)
        {
            await using var tx = await db.Database.BeginTransactionAsync();
            var now = DateTime.Now;
            var changed = await db.Database.ExecuteSqlInterpolatedAsync(
                $"UPDATE Orders SET OrderStatus = {(int)to}, LastUpdatedOn = {now} WHERE Id = {id} AND OrderStatus = {(int)from}");
            if (changed == 0) return false;
            if (to == OrderStatus.PickedUp) await Donations.Collected(db, id, donated);
            if (to is OrderStatus.Completed or OrderStatus.Cancelled) await Rewards.OrderEnded(db, id, delivered: to == OrderStatus.Completed);
            if (to == OrderStatus.Completed) await Referrals.FirstOrderDelivered(db, id);
            if (to == OrderStatus.Cancelled) await VendorWallet.ReturnFee(db, id);
            if (to == OrderStatus.Completed) await RouteTransfers.Queue(db, id);
            if (to == OrderStatus.Completed) await VendorWallet.RepayCoins(db, id);
            await Tracking.TripEnded(db, id, to);
            await Record(db, id, to, now, userId);
            await tx.CommitAsync();
            return true;
        }

        /// <summary>Gives the job to the laundry and takes what it owes for the order from its wallet.</summary>
        public static async Task<(AcceptResult Result, WalletState? Wallet)> Accept(ApplicationDbContext db, MobileOptions options, Guid id, string userId, double marginPercent)
        {
            await using var tx = await db.Database.BeginTransactionAsync();
            var order = await db.Orders.AsNoTracking().SingleOrDefaultAsync(o => o.Id == id);
            if (order == null) return (AcceptResult.Taken, null);
            var vendorFee = (await db.CurrentSettings(options)).VendorFee;
            var (paid, wallet) = await VendorWallet.Charge(db, options, userId, id, VendorWallet.ChargesFor(order, vendorFee, marginPercent));
            if (!paid) return (AcceptResult.WalletLow, wallet);
            var now = DateTime.Now;
            var changed = await db.Database.ExecuteSqlInterpolatedAsync(
                $@"UPDATE Orders SET ServicerId = {userId}, MarginPercent = {marginPercent}, VendorFee = {vendorFee}, OrderStatus = {(int)OrderStatus.ForPickup}, LastUpdatedOn = {now}
                   WHERE Id = {id} AND ServicerId IS NULL AND AddressId IS NOT NULL AND (ShopId IS NULL OR ShopId = {userId})
                     AND OrderStatus IN ({(int)OrderStatus.Confirmed}, {(int)OrderStatus.ForPickup})");
            if (changed == 0) return (AcceptResult.Taken, null); // nothing saved: the fee is not taken
            await Record(db, id, OrderStatus.ForPickup, now, userId);
            await tx.CommitAsync();
            return (AcceptResult.Accepted, wallet);
        }

        private static Task Record(ApplicationDbContext db, Guid id, OrderStatus status, DateTime at, string userId)
        {
            db.OrderEvents.Add(new OrderEvent { Id = Guid.NewGuid(), OrderId = id, Status = status, At = at, ByUserId = userId });
            return db.SaveChangesAsync();
        }
    }

    public enum AcceptResult { Accepted, Taken, WalletLow }

    /// <summary>How an order's total is shared: the laundry keeps the rest after the platform fee, its own fee and the margin.</summary>
    public record OrderMoney(double Clothes, double Margin, double VendorFee, double Earnings)
    {
        /// <param name="amount">The total before any coin discount.</param>
        /// <param name="vendorFee">The laundry's own fee for the order, on top of the customer's platform fee.</param>
        public static OrderMoney Of(double amount, double platformFee, double deliveryFee, double marginPercent, double vendorFee)
        {
            var clothes = amount - platformFee - deliveryFee;
            var margin = Math.Round(clothes * marginPercent / 100, 2);
            return new OrderMoney(clothes, margin, vendorFee, Math.Round(amount - platformFee - margin - vendorFee, 2));
        }

        public static OrderMoney Of(Orders o) => Of(o.Amount + o.Discount, o.PlatformFee, o.DeliveryFee, o.MarginPercent, o.VendorFee);
    }

    public enum Viewer { Customer, AssignedServicer, Browsing }

    public static class OrderView
    {
        public static string Number(Guid id) => "ELS-" + id.ToString("N")[..6].ToUpperInvariant();

        public static Dictionary<string, object?> From(Orders o, Viewer viewer)
        {
            var view = new Dictionary<string, object?>
            {
                ["id"] = o.Id,
                ["number"] = Number(o.Id),
                ["status"] = o.OrderStatus.ToString(),
                ["orderedOn"] = o.OrderedOn,
                ["amount"] = o.Amount,
                ["discount"] = o.Discount,
                ["paymentMethod"] = o.PaymentMethod ?? "Website order",
                ["pieces"] = o.Items.Sum(i => i.ItemCount),
                ["items"] = o.Items.Select(i => new { name = i.ItemName ?? i.ItemType, count = i.ItemCount, price = i.ItemPrice, note = i.Note, photo = i.PhotoId }),
                ["pickupFrom"] = o.PickupFrom,
                ["pickupTo"] = o.PickupTo,
                ["pickupNow"] = o.PickupNow,
                ["deliveryFrom"] = o.DeliveryFrom,
                ["deliveryTo"] = o.DeliveryTo,
                ["preferences"] = (o.Preferences ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries),
                ["instructions"] = o.Instructions,
                ["shop"] = o.ShopName,
                ["shopId"] = o.ShopId,
                ["atCounter"] = o.AtCounter,
                ["donatePieces"] = o.DonatePieces,
                ["donatedPieces"] = o.DonatedPieces,
                ["canDecline"] = viewer == Viewer.Browsing && o.ShopId != null && o.OrderStatus == OrderStatus.Confirmed,
                ["area"] = o.Address == null ? null : $"{o.Address.City} {o.Address.Pincode}",
            };
            // Home address, name and phone are shared only with the servicer who took the job.
            if (viewer != Viewer.Browsing)
            {
                view["address"] = o.Address;
                view["customer"] = $"{o.User.FirstName} {o.User.LastName}".Trim();
                view["phone"] = o.Address?.ContactPhone ?? o.User.PhoneNumber;
                // The bill adds up line by line: clothes + delivery + platform fee − coins = total.
                view["deliveryFee"] = o.DeliveryFee;
                view["platformFee"] = o.PlatformFee;
            }
            if (viewer == Viewer.AssignedServicer)
            {
                var money = OrderMoney.Of(o);
                view["clothes"] = money.Clothes;
                view["margin"] = money.Margin;
                view["vendorFee"] = money.VendorFee;
                view["earnings"] = money.Earnings;
            }
            if (viewer == Viewer.Customer)
            {
                view["deliveryPin"] = o.DeliveryPin;
                view["canCancel"] = o.PaymentMethod == AppPayments.Online
                ? AppPayments.Unpaid.Contains(o.OrderStatus) // once paid online, cancelling needs a refund
                : o.PaymentMethod != null && (o.OrderStatus == OrderStatus.Confirmed || o.OrderStatus == OrderStatus.ForPickup);
            view["canPay"] = o.PaymentMethod == AppPayments.Online && AppPayments.Unpaid.Contains(o.OrderStatus);
            }
            return view;
        }

        public static async Task<Dictionary<string, object?>> WithHistory(ApplicationDbContext db, Orders o, Viewer viewer)
        {
            var view = From(o, viewer);
            view["history"] = (await db.OrderEvents.AsNoTracking().Where(e => e.OrderId == o.Id).OrderBy(e => e.At).ToListAsync())
                .Select(e => new { status = e.Status.ToString(), at = e.At });
            if (viewer == Viewer.Customer)
            {
                var rating = await db.ShopRatings.AsNoTracking().SingleOrDefaultAsync(r => r.OrderId == o.Id);
                view["canRate"] = o.OrderStatus == OrderStatus.Completed && o.ServicerId != null;
                view["stars"] = rating?.Stars;
                view["comment"] = rating?.Comment;
                view["care"] = rating?.Care;
                view["speed"] = rating?.Speed;
                view["service"] = rating?.Service;
                view["coinsEarned"] = await db.CoinEntries.Where(c => c.OrderId == o.Id && c.Kind == CoinKind.OrderReward).Select(c => c.Coins).SingleOrDefaultAsync();
                view["donationCoins"] = await db.CoinEntries.Where(c => c.OrderId == o.Id && c.Kind == CoinKind.Donation).Select(c => c.Coins).SingleOrDefaultAsync();
            }
            if (viewer == Viewer.Customer && o.ServicerId != null)
                view["servicer"] = await db.Users.Where(u => u.Id == o.ServicerId)
                    .Select(u => new { name = o.ShopName ?? u.FirstName + " " + u.LastName, phone = u.PhoneNumber }).SingleOrDefaultAsync();
            if (viewer == Viewer.AssignedServicer)
                view["tags"] = (await db.GarmentTags.AsNoTracking().Where(t => t.OrderId == o.Id).OrderBy(t => t.Number).ToListAsync())
                    .Select(t => new { t.Code, t.Number, item = t.ItemName, scanned = t.ScannedStatus == o.OrderStatus });
            return view;
        }
    }
}
