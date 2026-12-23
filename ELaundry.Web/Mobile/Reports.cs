using ELaundry.Web.Data;
using Microsoft.EntityFrameworkCore;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    public enum ReportFor { Admin, Laundry, Customer }

    /// <summary>Totals over delivered orders, by the day they were delivered.</summary>
    public static class Reports
    {
        private const int MaxDays = 400;

        public static string? Invalid(DateTime from, DateTime to) =>
            to.Date < from.Date ? "The end date is before the start date."
            : (to.Date - from.Date).TotalDays > MaxDays ? "Choose a period of up to a year."
            : null;

        public static async Task<object> Build(ApplicationDbContext db, DateTime from, DateTime to, ReportFor audience, string? userId)
        {
            from = from.Date; to = to.Date;
            var end = to.AddDays(1);
            var scope = db.Orders.AsNoTracking().Where(o => o.LastUpdatedOn >= from && o.LastUpdatedOn < end);
            if (audience == ReportFor.Laundry) scope = scope.Where(o => o.ServicerId == userId);
            if (audience == ReportFor.Customer) scope = scope.Where(o => o.User.Id == userId);

            var cancelled = await scope.CountAsync(o => o.OrderStatus == OrderStatus.Cancelled);
            var done = scope.Where(o => o.OrderStatus == OrderStatus.Completed);
            // Fees laundries already paid from their wallet, so they no longer owe them.
            var feesPaid = audience == ReportFor.Customer ? new Dictionary<Guid, decimal>() : await db.WalletEntries
                .Where(e => (e.Kind == WalletKind.OrderFee || e.Kind == WalletKind.LaundryFee || e.Kind == WalletKind.MarginTaken || e.Kind == WalletKind.FeeReturned
                        || e.Kind == WalletKind.CoinsRepaid)
                    && e.OrderId != null && done.Select(o => (Guid?)o.Id).Contains(e.OrderId))
                .GroupBy(e => e.OrderId!.Value).Select(g => new { g.Key, Paid = -g.Sum(e => e.Amount) })
                .ToDictionaryAsync(g => g.Key, g => g.Paid);
            var orders = (await done.Select(o => new
            {
                o.Id, Day = o.LastUpdatedOn, o.Amount, o.Discount, o.PlatformFee, o.DeliveryFee, o.MarginPercent, o.VendorFee, o.ServicerId,
                CustomerId = o.User.Id, Customer = o.User.FirstName + " " + o.User.LastName,
                // App orders are paid to the laundry in cash; website orders are paid online to the platform.
                Cash = o.PaymentMethod != null && o.PaymentMethod != AppPayments.Online,
                Items = o.Items.Select(i => new { Name = i.ItemName ?? i.ItemType, i.ItemCount, i.ItemPrice }).ToList(),
            }).ToListAsync()).Select(o =>
            {
                var m = OrderMoney.Of(o.Amount + o.Discount, o.PlatformFee, o.DeliveryFee, o.MarginPercent, o.VendorFee);
                return new
                {
                    o.Day, o.Amount, o.Discount, o.PlatformFee, o.DeliveryFee, o.VendorFee, o.ServicerId, o.CustomerId, o.Customer, o.Items, m.Clothes, m.Margin, m.Earnings,
                    // Positive: the laundry owes the platform. Negative: the platform owes the laundry.
                    Due = o.ServicerId == null ? 0 : Math.Round((o.Cash ? o.Amount : 0) - m.Earnings - (double)feesPaid.GetValueOrDefault(o.Id), 2),
                };
            }).ToList();

            static double R(double v) => Math.Round(v, 2);
            double Headline(double amount, double earnings) => audience == ReportFor.Laundry ? earnings : amount;

            var byDay = (to - from).TotalDays <= 31;
            var starts = new List<DateTime>();
            for (var d = byDay ? from : new DateTime(from.Year, from.Month, 1); d <= to; d = byDay ? d.AddDays(1) : d.AddMonths(1)) starts.Add(d);
            var series = starts.Select(s =>
            {
                var e = byDay ? s.AddDays(1) : s.AddMonths(1);
                var part = orders.Where(o => o.Day >= s && o.Day < e).ToList();
                return new { from = s.ToString("yyyy-MM-dd"), orders = part.Count, amount = R(part.Sum(o => Headline(o.Amount, o.Earnings))) };
            }).ToList();

            var report = new Dictionary<string, object?>
            {
                ["from"] = from.ToString("yyyy-MM-dd"),
                ["to"] = to.ToString("yyyy-MM-dd"),
                ["byDay"] = byDay,
                ["delivered"] = orders.Count,
                ["cancelled"] = cancelled,
                ["pieces"] = orders.Sum(o => o.Items.Sum(i => i.ItemCount)),
                ["total"] = R(orders.Sum(o => o.Amount)),
                ["discounts"] = R(orders.Sum(o => o.Discount)),
                ["series"] = series,
                ["items"] = orders.SelectMany(o => o.Items).GroupBy(i => i.Name)
                    .Select(g => new { name = g.Key, count = g.Sum(i => i.ItemCount), amount = R(g.Sum(i => i.ItemCount * i.ItemPrice)) })
                    .OrderByDescending(i => i.count).ThenBy(i => i.name).Take(10),
            };
            if (audience == ReportFor.Customer) return report;

            report["clothes"] = R(orders.Sum(o => o.Clothes));
            report["deliveryFees"] = R(orders.Sum(o => o.DeliveryFee));
            report["platformFees"] = R(orders.Sum(o => o.PlatformFee));
            report["vendorFees"] = R(orders.Sum(o => o.VendorFee));
            report["margin"] = R(orders.Sum(o => o.Margin));
            report["earnings"] = R(orders.Sum(o => o.Earnings));
            report["due"] = R(orders.Sum(o => o.Due));
            if (audience == ReportFor.Laundry) return report;

            report["income"] = R(orders.Sum(o => o.PlatformFee + o.VendorFee + o.Margin - o.Discount));
            var names = await db.Users.AsNoTracking().Where(u => orders.Select(o => o.ServicerId).Distinct().Contains(u.Id))
                .Select(u => new { u.Id, Name = db.Shops.Where(s => s.LaundryId == u.Id).Select(s => s.Name).FirstOrDefault() ?? u.FirstName + " " + u.LastName })
                .ToDictionaryAsync(u => u.Id, u => u.Name);
            report["laundries"] = orders.Where(o => o.ServicerId != null).GroupBy(o => o.ServicerId!).Select(g => new
            {
                name = names.GetValueOrDefault(g.Key, "Removed account"), orders = g.Count(), total = R(g.Sum(o => o.Amount)),
                earnings = R(g.Sum(o => o.Earnings)), due = R(g.Sum(o => o.Due)),
            }).OrderByDescending(l => l.total);
            report["customers"] = orders.GroupBy(o => o.CustomerId).Select(g => new
            {
                name = g.First().Customer, orders = g.Count(), total = R(g.Sum(o => o.Amount)),
            }).OrderByDescending(c => c.total).Take(10);
            return report;
        }
    }
}
