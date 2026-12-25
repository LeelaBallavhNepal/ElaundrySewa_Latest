using ELaundry.Web.Data;
using Microsoft.EntityFrameworkCore;
using System.Security.Cryptography;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>Created is false when the same order id was sent again.</summary>
    public record Placed(string? Error = null, int Status = 400, string? Code = null, bool Created = true);

    /// <summary>Places orders, for a customer in the app or for a client by an admin.</summary>
    public static class OrderPlacement
    {
        public static readonly string[] AllowedPreferences =
        {
            "Light starch", "Heavy starch", "On hanger", "Folded", "Fragrance-free", "Wash whites separately", "Cold wash", "Air dry",
        };

        public static Task<List<Address>> Addresses(ApplicationDbContext db, string userId) =>
            db.Address.AsNoTracking().Where(a => a.User.Id == userId && !a.IsArchived).ToListAsync();

        public static async Task<Address> AddAddress(ApplicationDbContext db, string userId, AddressRequest input)
        {
            var address = new Address
            {
                Id = Guid.NewGuid(), Label = input.Label, Street = input.Street, Landmark = input.Landmark, City = input.City, State = input.State,
                Pincode = input.Pincode, ContactPhone = input.ContactPhone, CountryCode = "IN", User = await db.Users.SingleAsync(u => u.Id == userId),
            };
            db.Address.Add(address);
            await db.SaveChangesAsync();
            return address;
        }

        public static async Task<Placed> Place(ApplicationDbContext db, MobileOptions options, PlaceOrderRequest input, string userId, string byUserId)
        {
            if (input.Id == Guid.Empty) return new Placed(Error: "The order id is missing.");
            await using var tx = await db.Database.BeginTransactionAsync();
            await Rewards.Lock(db, userId);
            var existing = await db.Orders.Where(o => o.Id == input.Id).Select(o => o.User.Id).SingleOrDefaultAsync();
            if (existing == userId) return new Placed(Created: false);
            if (existing != null) return new Placed(Error: "Please try again.", Status: 409);

            var address = await db.Address.SingleOrDefaultAsync(a => a.Id == input.AddressId && a.User.Id == userId && !a.IsArchived);
            if (address == null) return new Placed(Error: "Choose an address.");
            var pickup = input.PickupNow ? BookNow(options) : PickupSlots().SingleOrDefault(s => s.From == input.PickupFrom);
            if (pickup == null)
                return new Placed(Error: input.PickupNow
                    ? $"Book now is only open from {Hour(options.BookNowFromHour)} to {Hour(options.BookNowUntilHour)}. Choose a pickup time."
                    : "That pickup time is no longer available. Choose another.");
            var delivery = DeliverySlots(options).SingleOrDefault(s => s.From == input.DeliveryFrom);
            if (delivery == null || delivery.From < pickup.To.AddHours(options.TurnaroundHours))
                return new Placed(Error: $"Delivery must be at least {options.TurnaroundHours} hours after pickup.");

            var shop = await Shops.Find(db, input.ShopId, userId);
            if (shop == null) return new Placed(Error: "This laundry isn't taking orders right now. Choose another.");
            var fees = await db.CurrentSettings(options);
            var (items, amount, problem) = await Price(db, shop.LaundryId, input.Lines, fees.PlatformFee + fees.DeliveryFee);
            if (problem != null) return problem;
            var rewards = await Rewards.Settings(db);
            var discount = input.UseCoins ? Rewards.Discount(rewards, await Rewards.Balance(db, userId), items.Sum(i => i.ItemCount * i.ItemPrice)) : 0;
            amount = Math.Round(amount - discount, 2);
            if (Differs(input.ExpectedTotal, amount)) return PricesChanged;
            // The customer's photos of the clothes, kept with the order (in this transaction, so a failed order keeps none).
            if (await OrderPhotos.Attach(db, userId, input.Id, input.Lines, items) is string photoProblem) return new Placed(Error: photoProblem);

            var now = DateTime.Now;
            var order = new Orders
            {
                Id = input.Id,
                User = await db.Users.SingleAsync(u => u.Id == userId),
                Address = address,
                ShopId = shop.LaundryId,
                ShopName = shop.Name,
                Items = items,
                Amount = amount,
                Discount = discount,
                CoinsUsed = discount * rewards.CoinsPerRupee,
                PlatformFee = fees.PlatformFee,
                DeliveryFee = fees.DeliveryFee,
                OrderedOn = now,
                LastUpdatedOn = now,
                // Paid online: no laundry sees it until Razorpay says it's paid (AppPayments.Check).
                OrderStatus = input.PayOnline ? OrderStatus.ConfirmOrder : OrderStatus.Confirmed,
                PickupFrom = pickup.From,
                PickupTo = pickup.To,
                PickupNow = input.PickupNow,
                DeliveryFrom = delivery.From,
                DeliveryTo = delivery.To,
                Preferences = Allowed(input.Preferences),
                Instructions = string.IsNullOrWhiteSpace(input.Instructions) ? null : input.Instructions.Trim(),
                PaymentMethod = input.PayOnline ? AppPayments.Online : "Cash on delivery",
                DeliveryPin = RandomNumberGenerator.GetInt32(0, 10000).ToString("D4"),
                DonatePieces = input.DonatePieces,
            };
            db.Orders.Add(order);
            if (order.CoinsUsed > 0) Rewards.Add(db, $"spent:{order.Id}", userId, -order.CoinsUsed, CoinKind.Spent, order.Id);
            db.OrderEvents.Add(new OrderEvent { Id = Guid.NewGuid(), OrderId = order.Id, Status = order.OrderStatus, At = now, ByUserId = byUserId });
            await db.SaveChangesAsync();
            await tx.CommitAsync();
            return new Placed();
        }

        /// <summary>Clothes handed in at the shop: the laundry already has them, and the customer collects them there.</summary>
        public static async Task<Placed> PlaceAtCounter(ApplicationDbContext db, MobileOptions options, CounterOrderRequest input, string customerId, string laundryId)
        {
            if (input.Id == Guid.Empty) return new Placed(Error: "The order id is missing.");
            var ready = ReadySlots().SingleOrDefault(s => s.From == input.ReadyFrom);
            if (ready == null) return new Placed(Error: "Choose when the clothes will be ready.");
            var shop = await Shops.OwnShop(db, laundryId);
            var fees = await db.CurrentSettings(options);
            var (items, amount, problem) = await Price(db, laundryId, input.Lines, fees.PlatformFee);
            if (problem != null) return problem;
            if (Differs(input.ExpectedTotal, amount)) return PricesChanged;

            // Counter orders are paid in cash at the shop too, so the fees come from the wallet. No margin: a walk-in is
            // the laundry's own customer, not one the app brought.
            var (paid, wallet) = await VendorWallet.Charge(db, options, laundryId, input.Id,
                [new("fee", (decimal)fees.PlatformFee, WalletKind.OrderFee), new("vfee", (decimal)fees.VendorFee, WalletKind.LaundryFee)]);
            if (!paid) return new Placed(Error: wallet.LowMessage, Status: 409, Code: "wallet-low");

            var now = DateTime.Now;
            db.Orders.Add(new Orders
            {
                Id = input.Id,
                User = await db.Users.SingleAsync(u => u.Id == customerId),
                ShopId = laundryId,
                ShopName = shop.Name,
                ServicerId = laundryId,
                AtCounter = true,
                Items = items,
                Amount = amount,
                PlatformFee = fees.PlatformFee,
                VendorFee = fees.VendorFee,
                OrderedOn = now,
                LastUpdatedOn = now,
                OrderStatus = OrderStatus.PickedUp,
                DeliveryFrom = ready.From,
                DeliveryTo = ready.To,
                Preferences = Allowed(input.Preferences),
                Instructions = string.IsNullOrWhiteSpace(input.Instructions) ? null : input.Instructions.Trim(),
                PaymentMethod = "Cash on collection",
            });
            db.OrderEvents.Add(new OrderEvent { Id = Guid.NewGuid(), OrderId = input.Id, Status = OrderStatus.PickedUp, At = now, ByUserId = laundryId });
            await db.SaveChangesAsync();
            return new Placed();
        }

        private static bool Differs(double? expected, double amount) => expected is double e && Math.Abs(e - amount) > 0.005;
        private static Placed PricesChanged => new(Error: "Prices, fees or coins have changed. Check the new total and order again.", Status: 409, Code: "prices-changed");

        /// <summary>Prices always come from the shop's list on the server, never from the app.</summary>
        private static async Task<(List<Items> Items, double Amount, Placed? Problem)> Price(ApplicationDbContext db, string shopId, List<OrderLine> lines, double fees)
        {
            var ids = lines.Select(l => l.PriceId).Distinct().ToList();
            var prices = await db.ShopItems.AsNoTracking().Where(p => ids.Contains(p.Id) && p.LaundryId == shopId && p.IsActive).ToDictionaryAsync(p => p.Id);
            if (prices.Count != ids.Count) return (new(), 0, new Placed(Error: "The price list has changed. Check your items and order again.", Status: 409, Code: "prices-changed"));
            var amount = Math.Round(lines.Sum(l => l.Count * prices[l.PriceId].Price) + fees, 2);
            return (lines.Select(l =>
            {
                var p = prices[l.PriceId];
                return new Items
                {
                    Id = Guid.NewGuid(), ItemType = "SHOP", ItemCount = l.Count, ItemPrice = p.Price, Note = l.Note,
                    ItemName = OrderName(p),
                };
            }).ToList(), amount, null);
        }

        /// <summary>How an item is called on orders, invoices and tags.</summary>
        public static string OrderName(ShopItem p) => p.Service == Shops.CleanService ? p.Name : $"{p.Name} ({p.Service})";

        private static string Allowed(List<string> preferences) => string.Join(",", preferences.Where(p => AllowedPreferences.Contains(p)).Distinct());

        public static IEnumerable<Slot> SlotsFor(int firstDay, int days) =>
            from day in Enumerable.Range(firstDay, days)
            from hour in new[] { 8, 11, 14, 17 }
            // Unspecified: local wall-clock time without an offset, so the app shows it unconverted.
            let start = DateTime.SpecifyKind(DateTime.Today.AddDays(day).AddHours(hour), DateTimeKind.Unspecified)
            select new Slot(start, start.AddHours(3));

        /// <summary>A pickup as soon as possible, or null outside the hours it is offered.</summary>
        public static Slot? BookNow(MobileOptions options)
        {
            var now = DateTime.Now;
            if (now.Hour < options.BookNowFromHour || now.Hour >= options.BookNowUntilHour) return null;
            var start = DateTime.SpecifyKind(new DateTime(now.Year, now.Month, now.Day, now.Hour, now.Minute, 0), DateTimeKind.Unspecified);
            return new Slot(start, start.AddMinutes(options.BookNowMinutes));
        }

        /// <summary>"7 AM", "7 PM", the way the app shows times.</summary>
        public static string Hour(int hour) => DateTime.Today.AddHours(hour).ToString("h tt", System.Globalization.CultureInfo.InvariantCulture);

        public static List<Slot> PickupSlots() => SlotsFor(0, 7).Where(s => s.From > DateTime.Now.AddHours(1)).ToList();

        public static List<Slot> ReadySlots() => SlotsFor(0, 14).Where(s => s.To > DateTime.Now).ToList();

        public static List<Slot> DeliverySlots(MobileOptions options) => SlotsFor(options.TurnaroundHours / 24, 14).ToList();
    }
}
