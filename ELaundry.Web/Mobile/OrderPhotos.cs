using ELaundry.Web.Data;
using Microsoft.EntityFrameworkCore;

namespace ELaundry.Web.Mobile
{
    /// <summary>Customers' photos of the clothes they send, kept with the order as evidence of what was handed over.</summary>
    public static class OrderPhotos
    {
        public const int MostBytes = 4_000_000;

        /// <summary>Photos one customer may have waiting for an order in a day, so uploads can't fill the database.</summary>
        public const int MostWaiting = 60;

        /// <summary>
        /// Puts the customer's photos on the order's items, in the same order as the lines. Null when every photo named is the
        /// customer's own and not on another order; otherwise the reason. Saved with the order.
        /// </summary>
        public static async Task<string?> Attach(ApplicationDbContext db, string userId, Guid orderId, List<OrderLine> lines, List<Items> items)
        {
            var ids = lines.Where(l => l.PhotoId != null).Select(l => l.PhotoId!.Value).Distinct().ToList();
            if (ids.Count == 0) return null;
            var usable = await db.ItemPhotos.CountAsync(p => ids.Contains(p.Id) && p.UserId == userId && (p.OrderId == null || p.OrderId == orderId));
            if (usable != ids.Count) return "A photo couldn't be found. Add the photos again and place the order.";
            for (var i = 0; i < lines.Count; i++) items[i].PhotoId = lines[i].PhotoId;
            // Loading the photos would read their bytes, so only the order is set.
            await db.ItemPhotos.Where(p => ids.Contains(p.Id)).ExecuteUpdateAsync(s => s.SetProperty(p => p.OrderId, orderId));
            return null;
        }
    }
}
