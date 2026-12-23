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
        /// <summary>The code this customer shares with friends. Made the first time they open "Refer a friend".</summary>
        [JsonIgnore, System.ComponentModel.DataAnnotations.MaxLength(12)]
        public string? ReferralCode { get; set; }
        /// <summary>The customer whose code this one signed up with.</summary>
        [JsonIgnore, System.ComponentModel.DataAnnotations.MaxLength(450)]
        public string? ReferredById { get; set; }
        /// <summary>Where they heard about eLaundry Sewa, chosen at sign-up (see HeardFrom.Choices).</summary>
        [JsonIgnore, System.ComponentModel.DataAnnotations.MaxLength(20)]
        public string? HeardFrom { get; set; }
        /// <summary>When they signed up in the app. Null for older accounts and counter customers.</summary>
        [JsonIgnore]
        public DateTime? JoinedOn { get; set; }

        //public string EmailVerificationToken { get; set; }
    }
}
