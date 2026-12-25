using Microsoft.AspNetCore.Identity.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;

namespace ELaundry.Web.Data
{
    public class ApplicationDbContext : IdentityDbContext<ApplicationUser>
    {
        public ApplicationDbContext(DbContextOptions<ApplicationDbContext> options)
            : base(options)
        {
        }

        public DbSet<Address> Address { get; set; }
        public DbSet<Items> Items { get; set; }
        public DbSet<Orders> Orders { get; set; }
        public DbSet<PaymentAccounts> PaymentAccounts { get; set; }
        public DbSet<PriceMaster> PriceMaster { get; set; }
        public DbSet<OrderDetail> OrderDetail { get; set; }
        public DbSet<ItemCategory> Categories { get; set; }
        public DbSet<ApiToken> ApiTokens { get; set; }
        public DbSet<OrderEvent> OrderEvents { get; set; }
        public DbSet<PlatformSettings> PlatformSettings { get; set; }
        public DbSet<Shop> Shops { get; set; }
        public DbSet<ShopItem> ShopItems { get; set; }
        public DbSet<GarmentTag> GarmentTags { get; set; }
        public DbSet<RewardSettings> RewardSettings { get; set; }
        public DbSet<CoinEntry> CoinEntries { get; set; }
        public DbSet<Offer> Offers { get; set; }
        public DbSet<ShopRating> ShopRatings { get; set; }
        public DbSet<VendorWalletSettings> VendorWalletSettings { get; set; }
        public DbSet<WalletEntry> WalletEntries { get; set; }
        public DbSet<WalletTopUp> WalletTopUps { get; set; }
        public DbSet<RouteTransfer> RouteTransfers { get; set; }
        public DbSet<Withdrawal> Withdrawals { get; set; }
        public DbSet<DeviceToken> DeviceTokens { get; set; }
        public DbSet<AppNotification> Notifications { get; set; }
        public DbSet<NotificationPrefs> NotificationPrefs { get; set; }
        public DbSet<OrderTrack> OrderTracks { get; set; }
        public DbSet<PromoSettings> PromoSettings { get; set; }
        public DbSet<FeatureInterest> FeatureInterests { get; set; }
        public DbSet<ProblemReport> ProblemReports { get; set; }
        public DbSet<ProblemPhoto> ProblemPhotos { get; set; }
        public DbSet<ProblemMessage> ProblemMessages { get; set; }
        public DbSet<ItemPhoto> ItemPhotos { get; set; }

        protected override void OnModelCreating(ModelBuilder builder)
        {
            base.OnModelCreating(builder);
            // Photos are found by their order; they have no foreign keys, so a photo uploaded for an order never placed costs nothing else.
            builder.Entity<ItemPhoto>().HasIndex(p => p.OrderId);
            builder.Entity<ItemPhoto>().HasIndex(p => new { p.UserId, p.At });
            builder.Entity<PlatformSettings>().Property(s => s.Id).ValueGeneratedNever();
            builder.Entity<RewardSettings>().Property(s => s.Id).ValueGeneratedNever();
            builder.Entity<PromoSettings>().Property(s => s.Id).ValueGeneratedNever();
            builder.Entity<CoinEntry>().HasOne<ApplicationUser>().WithMany().HasForeignKey(c => c.UserId);
            builder.Entity<ShopRating>().HasOne<Orders>().WithOne().HasForeignKey<ShopRating>(r => r.OrderId);
            builder.Entity<ShopRating>().HasIndex(r => r.LaundryId);
            builder.Entity<ApiToken>().HasIndex(a => a.TokenHash).IsUnique();
            builder.Entity<ApiToken>().HasOne<ApplicationUser>().WithMany().HasForeignKey(a => a.UserId);
            builder.Entity<OrderEvent>().HasOne<Orders>().WithMany().HasForeignKey(a => a.OrderId);
            builder.Entity<Shop>().HasOne<ApplicationUser>().WithOne().HasForeignKey<Shop>(s => s.LaundryId);
            builder.Entity<ShopItem>().HasOne<Shop>().WithMany().HasForeignKey(i => i.LaundryId);
            builder.Entity<GarmentTag>().HasOne<Orders>().WithMany().HasForeignKey(t => t.OrderId);
            builder.Entity<GarmentTag>().HasIndex(t => new { t.OrderId, t.Number }).IsUnique(); // two requests can't tag an order twice
            builder.Entity<VendorWalletSettings>().Property(s => s.Id).ValueGeneratedNever();
            builder.Entity<WalletEntry>().Property(e => e.Amount).HasPrecision(18, 2);
            builder.Entity<WalletEntry>().HasOne<ApplicationUser>().WithMany().HasForeignKey(e => e.LaundryId);
            builder.Entity<WalletEntry>().HasIndex(e => new { e.LaundryId, e.At });
            builder.Entity<WalletTopUp>().Property(t => t.Amount).HasPrecision(18, 2);
            builder.Entity<WalletTopUp>().HasOne<ApplicationUser>().WithMany().HasForeignKey(t => t.LaundryId);
            builder.Entity<WalletTopUp>().HasIndex(t => new { t.LaundryId, t.Status });
            builder.Entity<RouteTransfer>().Property(t => t.Amount).HasPrecision(18, 2);
            builder.Entity<RouteTransfer>().HasOne<Orders>().WithOne().HasForeignKey<RouteTransfer>(t => t.OrderId);
            builder.Entity<RouteTransfer>().HasIndex(t => t.Status);
            builder.Entity<Withdrawal>().Property(w => w.Amount).HasPrecision(18, 2);
            builder.Entity<Withdrawal>().HasOne<ApplicationUser>().WithMany().HasForeignKey(w => w.LaundryId);
            builder.Entity<Withdrawal>().HasIndex(w => new { w.Status, w.RequestedAt });
            builder.Entity<Withdrawal>().HasIndex(w => new { w.LaundryId, w.RequestedAt });
            builder.Entity<DeviceToken>().HasIndex(d => d.Token).IsUnique();
            builder.Entity<DeviceToken>().HasOne<ApplicationUser>().WithMany().HasForeignKey(d => d.UserId);
            builder.Entity<AppNotification>().HasOne<ApplicationUser>().WithMany().HasForeignKey(n => n.UserId);
            builder.Entity<AppNotification>().HasIndex(n => new { n.UserId, n.CreatedUtc });
            builder.Entity<NotificationPrefs>().HasOne<ApplicationUser>().WithOne().HasForeignKey<NotificationPrefs>(p => p.UserId);
            builder.Entity<OrderTrack>().HasOne<Orders>().WithOne().HasForeignKey<OrderTrack>(t => t.OrderId);
            builder.Entity<ApplicationUser>().HasIndex(u => u.ReferralCode).IsUnique().HasFilter("[ReferralCode] IS NOT NULL");
            builder.Entity<ApplicationUser>().HasIndex(u => u.ReferredById);
            builder.Entity<FeatureInterest>().HasKey(f => new { f.UserId, f.Feature });
            builder.Entity<ProblemReport>(r =>
            {
                r.HasIndex(p => p.OrderId);
                r.HasIndex(p => new { p.LaundryId, p.Status });
                r.HasIndex(p => new { p.Status, p.UpdatedUtc });
                r.HasOne<Orders>().WithMany().HasForeignKey(p => p.OrderId).OnDelete(DeleteBehavior.Cascade);
                r.HasMany(p => p.Photos).WithOne().HasForeignKey(p => p.ReportId).OnDelete(DeleteBehavior.Cascade);
                r.HasMany(p => p.Messages).WithOne().HasForeignKey(m => m.ReportId).OnDelete(DeleteBehavior.Cascade);
            });
            builder.Entity<FeatureInterest>().HasOne<ApplicationUser>().WithMany().HasForeignKey(f => f.UserId);
        }
    }
}