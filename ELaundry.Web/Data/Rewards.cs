using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Data
{
    /// <summary>How customers earn and use coins. One row; until the admin saves it these defaults apply.</summary>
    public class RewardSettings
    {
        public int Id { get; set; } = 1;
        public bool IsOn { get; set; } = true;
        public int CoinsPerRupee { get; set; } = 10;
        /// <summary>The most of the clothes amount that coins can pay for.</summary>
        public int MaxDiscountPercent { get; set; } = 20;
        /// <summary>Earned when an order is delivered, per 100 rupees paid.</summary>
        public int CoinsPer100Rupees { get; set; } = 20;
        public int CoinsPerAd { get; set; } = 5;
        public int AdsPerDay { get; set; } = 3;
        /// <summary>For each old piece of clothing a laundry collects as a donation.</summary>
        public int CoinsPerDonatedPiece { get; set; } = 10;
        /// <summary>For the customer who shared their code, when the friend's first order is delivered.</summary>
        public int ReferrerCoins { get; set; } = 100;
        /// <summary>For the friend who signed up with a code, when their first order is delivered.</summary>
        public int FriendCoins { get; set; } = 50;
        /// <summary>Coins on the wheel, comma-separated. One spin a day; bigger prizes come up less often.</summary>
        [MaxLength(100)] public string SpinPrizes { get; set; } = "5,10,15,25,50,100";

        public List<int> Prizes() => SpinPrizes.Split(',').Select(int.Parse).ToList();
    }

    public enum CoinKind { Spin, Ad, OrderReward, Spent, Returned,
        /// <summary>A laundry turned coins into fee wallet money.</summary>
        Converted,
        /// <summary>For old clothes given away with a pickup.</summary>
        Donation,
        /// <summary>For inviting a friend, or for joining with a friend's code, once the friend's first order is delivered.</summary>
        Referral }

    /// <summary>A customer asked to hear when a coming-soon feature opens. One row per customer and feature.</summary>
    public class FeatureInterest
    {
        [MaxLength(450)] public string UserId { get; set; } = "";
        [MaxLength(20)] public string Feature { get; set; } = "";
        public DateTime At { get; set; }
    }

    /// <summary>One change to a customer's coins. The balance is the sum, so it can always be traced.</summary>
    public class CoinEntry
    {
        /// <summary>Says what the coins are for, e.g. "spin:{user}:{day}", so the same thing can't count twice.</summary>
        [Key, MaxLength(200)] public string Id { get; set; } = "";
        [MaxLength(450)] public string UserId { get; set; } = "";
        public int Coins { get; set; }
        public CoinKind Kind { get; set; }
        public Guid? OrderId { get; set; }
        public DateTime At { get; set; }
    }

    public enum OfferKind
    {
        /// <summary>A tip, special or festive greeting at the top of the home page.</summary>
        Banner,
        /// <summary>An affiliate product link.</summary>
        Product,
        /// <summary>A link to an app.</summary>
        App,
        /// <summary>Shown when a customer watches an ad for coins.</summary>
        Ad
    }

    /// <summary>Something the admin shows on the customer's home page.</summary>
    public class Offer
    {
        public Guid Id { get; set; }
        public OfferKind Kind { get; set; }
        [MaxLength(80)] public string Title { get; set; } = "";
        [MaxLength(200)] public string? Text { get; set; }
        [MaxLength(1000)] public string? Link { get; set; }
        /// <summary>Banner look: tip, special or festive.</summary>
        [MaxLength(20)] public string? Style { get; set; }
        /// <summary>Clothes this product goes with, e.g. "shirt". Used to suggest it from past orders.</summary>
        [MaxLength(80)] public string? GoesWith { get; set; }
        /// <summary>First and last day it is shown. Empty means no limit.</summary>
        public DateTime? StartsOn { get; set; }
        public DateTime? EndsOn { get; set; }
        public bool IsActive { get; set; } = true;
        public byte[]? Picture { get; set; }
        [MaxLength(20)] public string? PictureType { get; set; }
        public Guid? PictureVersion { get; set; }
        public int Opened { get; set; }
        public DateTime CreatedOn { get; set; }
    }

    /// <summary>A customer's rating of one delivered order.</summary>
    public class ShopRating
    {
        [Key] public Guid OrderId { get; set; }
        [MaxLength(450)] public string LaundryId { get; set; } = "";
        public int Stars { get; set; }
        /// <summary>The three parts of the rating, 1 to 5. Null on ratings given before they were asked.</summary>
        public int? Care { get; set; }
        public int? Speed { get; set; }
        public int? Service { get; set; }
        [MaxLength(300)] public string? Comment { get; set; }
        public DateTime At { get; set; }
    }
}
