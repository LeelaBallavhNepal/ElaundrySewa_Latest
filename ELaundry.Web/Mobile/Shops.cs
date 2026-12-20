using ELaundry.Web.Data;
using Microsoft.EntityFrameworkCore;

namespace ELaundry.Web.Mobile
{
    public static class Shops
    {
        public const string CleanService = "Wash & clean";
        public const string IronService = "Iron only";
        private const string SharedIronCategory = "Iron / Polish";

        public static string? LogoUrl(string laundryId, Guid? version) => version == null ? null : $"shops/{laundryId}/logo?v={version:N}";

        /// <summary>Shops customers can order from: open, approved by the admin, with something to sell, and able to pay the fee for an order.</summary>
        public static IQueryable<Shop> Open(ApplicationDbContext db) =>
            db.Shops.AsNoTracking().Where(s => s.IsOpen && db.Users.Any(u => u.Id == s.LaundryId && u.IsActive)
                && db.ShopItems.Any(i => i.LaundryId == s.LaundryId && i.IsActive)
                // The same rule as VendorWallet.State: with the wallet on, the balance must cover one platform fee.
                && (!db.VendorWalletSettings.Any(w => w.IsOn)
                    || (db.WalletEntries.Where(e => e.LaundryId == s.LaundryId).Sum(e => (decimal?)e.Amount) ?? 0m)
                        >= (db.PlatformSettings.Select(p => (decimal?)p.PlatformFee).FirstOrDefault() ?? 0m)));

        /// <summary>An open shop, or the viewer's own shop even while it is closed.</summary>
        public static Task<Shop?> Find(ApplicationDbContext db, string? id, string viewerId) =>
            id == viewerId ? db.Shops.AsNoTracking().SingleOrDefaultAsync(s => s.LaundryId == id) : Open(db).SingleOrDefaultAsync(s => s.LaundryId == id);

        public static IOrderedQueryable<ShopItem> Items(ApplicationDbContext db, string laundryId) =>
            db.ShopItems.AsNoTracking().Where(i => i.LaundryId == laundryId)
                .OrderBy(i => i.Service == CleanService ? 0 : 1).ThenBy(i => i.Service).ThenBy(i => i.Category).ThenBy(i => i.Name);

        /// <summary>The first visit creates a closed shop with a copy of the standard price list to edit.</summary>
        public static async Task<Shop> OwnShop(ApplicationDbContext db, string laundryId, bool open = false)
        {
            var shop = await db.Shops.SingleOrDefaultAsync(s => s.LaundryId == laundryId);
            if (shop != null) return shop;

            var owner = await db.Users.AsNoTracking().SingleAsync(u => u.Id == laundryId);
            shop = new Shop { LaundryId = laundryId, Name = $"{owner.FirstName} {owner.LastName}", Phone = owner.PhoneNumber, IsOpen = open };
            if (shop.Name.Length > 80) shop.Name = shop.Name[..80];
            db.Shops.Add(shop);
            var standard = await db.PriceMaster.AsNoTracking().Include(p => p.Category).ToListAsync();
            db.ShopItems.AddRange(standard.Select(p =>
            {
                var iron = p.Category.Name == SharedIronCategory;
                return new ShopItem
                {
                    Id = Guid.NewGuid(), LaundryId = laundryId, Service = iron ? IronService : CleanService,
                    Category = iron ? "Ironing" : p.Category.Name, Name = p.Value.Trim(), Price = p.Amount,
                };
            }).DistinctBy(i => (i.Service, i.Category, i.Name.ToLowerInvariant())));
            try
            {
                await db.SaveChangesAsync();
                return shop;
            }
            catch (DbUpdateException)
            {
                // Two requests at once: the other one created it.
                db.ChangeTracker.Clear();
                return await db.Shops.SingleAsync(s => s.LaundryId == laundryId);
            }
        }
    }

    public static class Photo
    {
        /// <summary>The media type judged by the content, or null if it isn't a photo format we accept.</summary>
        public static string? TypeOf(byte[] b)
        {
            if (b.Length < 12) return null;
            if (b[0] == 0xFF && b[1] == 0xD8) return "image/jpeg";
            if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return "image/png";
            if (b[0] == 'R' && b[1] == 'I' && b[2] == 'F' && b[8] == 'W' && b[9] == 'E' && b[10] == 'B') return "image/webp";
            return null;
        }
    }
}
