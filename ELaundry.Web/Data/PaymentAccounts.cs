namespace ELaundry.Web.Data
{
    public class PaymentAccounts
    {
        public Guid Id { get; set; }
        public ApplicationUser User { get; set; }
        public string LinkedAccount { get; set; }
    }
}