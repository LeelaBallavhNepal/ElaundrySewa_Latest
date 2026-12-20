using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Data
{
    /// <summary>
    /// How laundries pay the platform fee in advance. One row; until the admin saves it these defaults apply.
    /// Off by default, so laundries are not cut off from orders before they have had a chance to top up.
    /// </summary>
    public class VendorWalletSettings
    {
        public int Id { get; set; } = 1;
        public bool IsOn { get; set; }
        /// <summary>Coins a laundry gives for ₹1 in its wallet.</summary>
        public int CoinsPerRupee { get; set; } = 100;
        /// <summary>The most rupees a laundry can get from coins in one day.</summary>
        public int MaxCoinRupeesPerDay { get; set; } = 10;
        public int MinTopUp { get; set; } = 50;
        public int MaxTopUp { get; set; } = 5000;
        public DateTime? UpdatedOn { get; set; }
        [MaxLength(450)] public string? UpdatedBy { get; set; }
    }

    public enum WalletKind
    {
        /// <summary>Paid in through Razorpay.</summary>
        TopUp,
        /// <summary>Coins turned into wallet money.</summary>
        FromCoins,
        /// <summary>The platform fee for an order the laundry took.</summary>
        OrderFee,
        /// <summary>The fee back, for an order cancelled after the laundry took it.</summary>
        FeeReturned,
        /// <summary>Added or taken by the admin, for example cash paid at the office.</summary>
        Adjustment
    }

    /// <summary>One change to a laundry's wallet, in rupees. The balance is the sum, so it can always be traced.</summary>
    public class WalletEntry
    {
        /// <summary>Says what the entry is for, e.g. "fee:{order}", so the same thing can't count twice.</summary>
        [Key, MaxLength(200)] public string Id { get; set; } = "";
        [MaxLength(450)] public string LaundryId { get; set; } = "";
        public decimal Amount { get; set; }
        public WalletKind Kind { get; set; }
        public Guid? OrderId { get; set; }
        [MaxLength(200)] public string? Note { get; set; }
        [MaxLength(450)] public string? ByUserId { get; set; }
        public DateTime At { get; set; }
    }

    public enum TopUpStatus { Waiting, Paid, Expired }

    /// <summary>A Razorpay payment link a laundry opened to add money. The wallet changes only once Razorpay says it is paid.</summary>
    public class WalletTopUp
    {
        /// <summary>Razorpay's payment link id, plink_...</summary>
        [Key, MaxLength(40)] public string Id { get; set; } = "";
        [MaxLength(450)] public string LaundryId { get; set; } = "";
        public decimal Amount { get; set; }
        [MaxLength(300)] public string Url { get; set; } = "";
        public TopUpStatus Status { get; set; }
        public DateTime CreatedAt { get; set; }
        public DateTime? PaidAt { get; set; }
    }

    public enum TransferStatus
    {
        /// <summary>Waiting to be sent, or for the laundry's linked account to be set.</summary>
        Waiting,
        Sent,
        /// <summary>Razorpay refused it several times. The admin can try again.</summary>
        Failed
    }

    /// <summary>The laundry's share of an order paid online, sent to its Razorpay linked account (Razorpay Route).</summary>
    public class RouteTransfer
    {
        [Key] public Guid OrderId { get; set; }
        [MaxLength(450)] public string LaundryId { get; set; } = "";
        /// <summary>The Razorpay payment the money is taken from, pay_...</summary>
        [MaxLength(40)] public string PaymentId { get; set; } = "";
        public decimal Amount { get; set; }
        public TransferStatus Status { get; set; }
        /// <summary>Razorpay's transfer id, trf_..., once sent.</summary>
        [MaxLength(40)] public string? TransferId { get; set; }
        [MaxLength(40)] public string? AccountId { get; set; }
        [MaxLength(300)] public string? Error { get; set; }
        public int Attempts { get; set; }
        public DateTime CreatedAt { get; set; }
        public DateTime? SentAt { get; set; }
    }
}
