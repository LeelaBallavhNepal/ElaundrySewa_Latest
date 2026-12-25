using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Data
{
    /// <summary>Fees set by the admin. One row; until it exists the "Mobile" section of appsettings applies.</summary>
    public class PlatformSettings
    {
        public int Id { get; set; } = 1;
        public double PlatformFee { get; set; }
        public double DeliveryFee { get; set; }
        /// <summary>Optional share of the clothes amount kept by the platform. 0 means off.</summary>
        public double MarginPercent { get; set; }
        /// <summary>Rupees the laundry pays for each order it takes, on top of the customer's platform fee. 0 means off.</summary>
        public double VendorFee { get; set; }
        /// <summary>Shown as Support in the app. Empty hides it.</summary>
        [MaxLength(200)] public string? SupportEmail { get; set; }
        [MaxLength(20)] public string? SupportPhone { get; set; }
        /// <summary>AdMob ad units for "Watch and earn" and the home banner, per platform. "test" means Google's test ads; empty means none.</summary>
        [MaxLength(100)] public string? AdRewardedAndroid { get; set; }
        [MaxLength(100)] public string? AdBannerAndroid { get; set; }
        [MaxLength(100)] public string? AdRewardedIos { get; set; }
        [MaxLength(100)] public string? AdBannerIos { get; set; }
        /// <summary>Customers can scan a photo of their clothes instead of picking them from the price list. Each scan costs an API call, so it starts off.</summary>
        public bool PhotoScan { get; set; }
        public DateTime? UpdatedOn { get; set; }
        [MaxLength(450)]
        public string? UpdatedBy { get; set; }
    }

    /// <summary>A signed-in mobile device. Only a hash of the token is stored.</summary>
    public class ApiToken
    {
        public Guid Id { get; set; }
        [MaxLength(64)]
        public string TokenHash { get; set; } = "";
        [MaxLength(450)]
        public string UserId { get; set; } = "";
        public DateTime CreatedUtc { get; set; }
        public DateTime ExpiresUtc { get; set; }
    }

    /// <summary>One entry in an order's tracking history.</summary>
    public class OrderEvent
    {
        public Guid Id { get; set; }
        public Guid OrderId { get; set; }
        public Enums.OrderStatus Status { get; set; }
        public DateTime At { get; set; }
        [MaxLength(450)]
        public string? ByUserId { get; set; }
    }

    /// <summary>A phone that gets push notifications for the signed-in account.</summary>
    public class DeviceToken
    {
        public Guid Id { get; set; }
        /// <summary>The Firebase Cloud Messaging registration token.</summary>
        [MaxLength(512)]
        public string Token { get; set; } = "";
        [MaxLength(450)]
        public string UserId { get; set; } = "";
        [MaxLength(10)]
        public string Platform { get; set; } = "";
        public DateTime UpdatedUtc { get; set; }
    }
}
