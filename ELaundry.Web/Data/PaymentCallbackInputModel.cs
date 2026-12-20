namespace ELaundry.Web.Data
{
    /// <summary>What the browser reports after the payment window. Only the failure texts are kept; the result is checked with Razorpay.</summary>
    public class PaymentCallbackInputModel
    {
        public Guid OrderId { get; set; }
        public bool IsSuccess { get; set; }
        public string? Code { get; set; }
        public string? PaymentFailureDescription { get; set; }
        public string? PaymentSource { get; set; }
        public string? PaymentFailureStep { get; set; }
        public string? PaymentFailureReason { get; set; }
    }
}
