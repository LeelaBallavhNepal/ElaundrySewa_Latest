using System.Text.Json.Serialization;

namespace ELaundry.Web.Data
{
    public class Address
    {
        public Guid Id { get; set; }
        public string Street { get; set; }
        public string City { get; set; }
        public string State { get; set; }
        public string Pincode { get; set; }
        public string CountryCode { get; set; }
        public string? Label { get; set; }
        public string? Landmark { get; set; }
        public string? ContactPhone { get; set; }
        public bool IsArchived { get; set; }
        [JsonIgnore]
        public ApplicationUser User { get; set; }
    }
}