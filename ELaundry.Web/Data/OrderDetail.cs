namespace ELaundry.Web.Data
{
    public class OrderDetail
    {
        public Guid Id { get; set; }
        public string? RazorPayOrderId { get; set; }
        public string? PaymentId { get; set; }
        public string? Signature { get; set; }
        public bool IsSuccess { get; set; }
        public virtual string OrderDetailId { get; set; }
        public string? Code { get; set; }
        public string? PaymentFailureDescription { get; set; }
        public string? PaymentSource { get; set; }
        public string? PaymentFailureStep { get; set; }
        public string? PaymentFailureReason { get; set; }
        public DateTime CreatedDate { get; set; }
    }
}