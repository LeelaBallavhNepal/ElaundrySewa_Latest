namespace ELaundry.Web.Data
{
    public class Items
    {
        public Guid Id { get; set; }
        public string ItemType { get; set; }
        public int ItemCount { get; set; }
        public Orders Orders { get; set; }
        public double ItemPrice { get; set; }
        /// <summary>Name at the time of ordering. Price keys are not unique, so the key alone can't identify it.</summary>
        public string? ItemName { get; set; }
        public string? Note { get; set; }
        /// <summary>The customer's photo of this item (an <see cref="ItemPhoto"/>), which may show other items of the order too.</summary>
        public Guid? PhotoId { get; set; }
    }
}