namespace ELaundry.Web.Data
{
    public class PriceMaster
    {
        public Guid Id { get; set; }
        public string Key { get; set; }
        public string Value { get; set; }
        public string? Description { get; set; }
        public double Amount { get; set; }
        public ItemCategory Category { get; set; }
    }
}
