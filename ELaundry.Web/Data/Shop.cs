using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Data
{
    /// <summary>What customers see of a laundry. Each laundry account has at most one.</summary>
    public class Shop
    {
        [Key, MaxLength(450)] public string LaundryId { get; set; } = "";
        [MaxLength(80)] public string Name { get; set; } = "";
        [MaxLength(300)] public string? About { get; set; }
        [MaxLength(120)] public string? Area { get; set; }
        [MaxLength(20)] public string? Phone { get; set; }
        /// <summary>Where the shop is, for "nearest". Set by the laundry from its phone.</summary>
        public double? Latitude { get; set; }
        public double? Longitude { get; set; }
        /// <summary>Customers can find and order from the shop only while it is open.</summary>
        public bool IsOpen { get; set; }
        public byte[]? Logo { get; set; }
        [MaxLength(20)] public string? LogoType { get; set; }
        /// <summary>Changes with the logo, so phones don't keep showing an old one.</summary>
        public Guid? LogoVersion { get; set; }
        /// <summary>The laundry's Razorpay Route linked account, acc_..., set by the admin. Online payments are shared to it.</summary>
        [MaxLength(40)] public string? RouteAccountId { get; set; }
        /// <summary>Where withdrawals are paid: a UPI id, or a bank account. Set by the laundry.</summary>
        [MaxLength(100)] public string? PayoutUpi { get; set; }
        [MaxLength(100)] public string? PayoutName { get; set; }
        [MaxLength(20)] public string? PayoutAccount { get; set; }
        [MaxLength(11)] public string? PayoutIfsc { get; set; }
    }

    /// <summary>One line of a laundry's price list. Orders copy the name and price, so editing or deleting it is safe.</summary>
    public class ShopItem
    {
        public Guid Id { get; set; }
        [MaxLength(450)] public string LaundryId { get; set; } = "";
        [MaxLength(40)] public string Service { get; set; } = "";
        [MaxLength(40)] public string Category { get; set; } = "";
        [MaxLength(80)] public string Name { get; set; } = "";
        public double Price { get; set; }
        public bool IsActive { get; set; } = true;
    }

    /// <summary>The QR label on one piece of an order.</summary>
    public class GarmentTag
    {
        [Key, MaxLength(12)] public string Code { get; set; } = "";
        public Guid OrderId { get; set; }
        /// <summary>1, 2, 3... within the order.</summary>
        public int Number { get; set; }
        [MaxLength(130)] public string ItemName { get; set; } = "";
        /// <summary>The order's status when this piece was last scanned.</summary>
        public Enums.OrderStatus? ScannedStatus { get; set; }
        public DateTime? ScannedAt { get; set; }
    }
}
