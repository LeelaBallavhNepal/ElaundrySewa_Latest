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
        /// <summary>The smallest amount a laundry can ask to withdraw.</summary>
        public int MinWithdrawal { get; set; } = 100;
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
        Adjustment,
        /// <summary>The laundry's share of an order the customer paid online, after the platform fee and margin.</summary>
        OnlineEarning,
        /// <summary>Money the laundry asked to have paid out to its bank or UPI.</summary>
        Withdrawal,
        /// <summary>A withdrawal the admin turned down, back in the wallet.</summary>
        WithdrawalReturned,
        /// <summary>Coins a customer used on a cash order: eLaundrySewa's discount, paid to the laundry.</summary>
        CoinsRepaid,
        /// <summary>The laundry's own fee for an order it took, on top of the customer's platform fee.</summary>
        LaundryFee,
        /// <summary>The platform's margin on a cash order: the customer paid the laundry, so it comes from the wallet.</summary>
        MarginTaken
    }

    public enum WithdrawalStatus { Requested, Paid, Rejected }

    /// <summary>
    /// A laundry asking for its wallet money. The amount leaves the wallet when asked, so it can't be spent twice;
    /// the admin pays it to the bank or UPI written on the request and marks it paid, or turns it down and it comes back.
    /// </summary>
    public class Withdrawal
    {
        public Guid Id { get; set; }
        [MaxLength(450)] public string LaundryId { get; set; } = "";
        public decimal Amount { get; set; }
        public WithdrawalStatus Status { get; set; }
        /// <summary>Where to pay, copied from the shop when asked: a UPI id, or an account number and IFSC.</summary>
        [MaxLength(100)] public string? Upi { get; set; }
        [MaxLength(100)] public string? AccountName { get; set; }
        [MaxLength(20)] public string? AccountNumber { get; set; }
        [MaxLength(11)] public string? Ifsc { get; set; }
        public DateTime RequestedAt { get; set; }
        public DateTime? DecidedAt { get; set; }
        [MaxLength(450)] public string? DecidedBy { get; set; }
        /// <summary>The bank's or UPI reference (UTR) of the payment, or why it was turned down.</summary>
        [MaxLength(200)] public string? Reference { get; set; }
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

    /// <summary>A Razorpay payment a laundry started to add money. The wallet changes only once Razorpay says it is paid.</summary>
    public class WalletTopUp
    {
        /// <summary>Razorpay's order id, order_..., paid inside the app; or a payment link id, plink_..., from older app versions.</summary>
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
