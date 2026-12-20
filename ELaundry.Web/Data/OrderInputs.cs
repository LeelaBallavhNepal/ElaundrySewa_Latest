namespace ELaundry.Web.Data
{
    /// <summary>One line the customer picked. The price is looked up on the server, never sent by the browser.</summary>
    public class OrderInputs
    {
        public Guid? OrderId { get; set; }
        /// <summary>Id of the price list entry. Its short key is not unique.</summary>
        public Guid PriceId { get; set; }
        public int ItemCount { get; set; }
    }

    public class OrderIdInput
    {
        public Guid OrderId { get; set; }
        public Guid? AddressId { get; set; }
    }

    public class AddressInput
    {
        public Guid? Id { get; set; }
        public string? Street { get; set; }
        public string? City { get; set; }
        public string? State { get; set; }
        public string? Pincode { get; set; }
        public string? CountryCode { get; set; }

        public bool IsComplete => new[] { Street, City, State, Pincode, CountryCode }.All(v => !string.IsNullOrWhiteSpace(v) && v.Length <= 200);

        public void CopyTo(Address a) =>
            (a.Street, a.City, a.State, a.Pincode, a.CountryCode) = (Street!.Trim(), City!.Trim(), State!.Trim(), Pincode!.Trim(), CountryCode!.Trim());
    }
}
