using Microsoft.AspNetCore.Identity;
using System.Text.Json.Serialization;

namespace ELaundry.Web.Data
{
    public class ApplicationUser : IdentityUser
    {
        public string FirstName { get; set; }
        public string LastName { get; set; }

        [JsonIgnore]
        public virtual ICollection<Address> Addresses { get; set; }
        [JsonIgnore]
        public virtual ICollection<Orders> Orders { get; set; }
        [JsonIgnore]
        public virtual ICollection<PaymentAccounts> PaymentAccounts { get; set; }
        public bool IsActive { get; set; }
        /// <summary>Premium clients can see reports about their own orders.</summary>
        [JsonIgnore]
        public bool IsPremium { get; set; }
        /// <summary>This laundry's own margin. Null means the default in PlatformSettings.</summary>
        [JsonIgnore]
        public double? MarginPercent { get; set; }
        /// <summary>The laundry that registered this customer at its counter.</summary>
        [JsonIgnore, System.ComponentModel.DataAnnotations.MaxLength(450)]
        public string? InvitedById { get; set; }

        //public string EmailVerificationToken { get; set; }
    }
}
