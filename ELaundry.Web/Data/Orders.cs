using System.ComponentModel.DataAnnotations;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Data
{
    public class Orders
    {
        public Guid Id { get; set; }
        public virtual ICollection<Items> Items { get; set; }
        public DateTime OrderedOn { get; set; }
        public OrderStatus OrderStatus { get; set; }
        public ApplicationUser User { get; set; }
        public DateTime LastUpdatedOn { get; set; }
        /// <summary>What the customer pays, after any discount.</summary>
        public double Amount { get; set; }
        /// <summary>Rupees paid with coins. The platform bears it, so the laundry's share doesn't change.</summary>
        public double Discount { get; set; }
        public int CoinsUsed { get; set; }
        // The fees are copied onto the order, so changing them later never alters past orders or reports.
        public double PlatformFee { get; set; }
        public double DeliveryFee { get; set; }
        /// <summary>Platform's share of the clothes amount, fixed when a laundry accepts the order.</summary>
        public double MarginPercent { get; set; }
        /// <summary>What the laundry pays for this order on top of the customer's platform fee, fixed when it accepts the order.</summary>
        public double VendorFee { get; set; }

        public Address? Address { get; set; }

        public ICollection<OrderDetail>? OrderDetail { get; set; }

        public DateTime? PickupFrom { get; set; }
        public DateTime? PickupTo { get; set; }
        public DateTime? DeliveryFrom { get; set; }
        public DateTime? DeliveryTo { get; set; }
        public string? Instructions { get; set; }
        /// <summary>Comma-separated care preferences, e.g. "Light starch,On hanger".</summary>
        public string? Preferences { get; set; }
        public string? PaymentMethod { get; set; }
        /// <summary>Code the customer gives at the door to confirm delivery.</summary>
        public string? DeliveryPin { get; set; }
        /// <summary>User id of the partner or rider who accepted the order.</summary>
        public string? ServicerId { get; set; }
        /// <summary>The laundry the customer chose. Null for website orders, which any laundry can accept.</summary>
        [MaxLength(450)]
        public string? ShopId { get; set; }
        /// <summary>The shop's name at the time of ordering.</summary>
        [MaxLength(80)]
        public string? ShopName { get; set; }
        /// <summary>Handed in and collected at the shop: no pickup, address, delivery fee or delivery PIN.</summary>
        public bool AtCounter { get; set; }
        /// <summary>Booked for pickup as soon as possible instead of in a chosen slot.</summary>
        public bool PickupNow { get; set; }
        /// <summary>Old clothes the customer gives away with this pickup, as they guessed when ordering.</summary>
        public int DonatePieces { get; set; }
        /// <summary>Donated pieces the laundry counted and took at pickup. Null until then.</summary>
        public int? DonatedPieces { get; set; }
    }
}