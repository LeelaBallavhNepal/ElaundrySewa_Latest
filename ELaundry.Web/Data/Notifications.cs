using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Data
{
    /// <summary>One entry in a person's in-app notification centre. Pushes copy the same words.</summary>
    public class AppNotification
    {
        public Guid Id { get; set; }
        [MaxLength(450)] public string UserId { get; set; } = "";
        /// <summary>order, offer or alert (for laundries and admins).</summary>
        [MaxLength(10)] public string Kind { get; set; } = "";
        [MaxLength(80)] public string Title { get; set; } = "";
        [MaxLength(240)] public string Body { get; set; } = "";
        /// <summary>A picture shown with the notification, as a path under /api/mobile/.</summary>
        [MaxLength(200)] public string? Image { get; set; }
        public Guid? OrderId { get; set; }
        /// <summary>Where a tap leads in the app: order, track, deals, jobs, wallet, approvals.</summary>
        [MaxLength(20)] public string? Action { get; set; }
        public DateTime CreatedUtc { get; set; }
        public DateTime? ReadUtc { get; set; }
    }

    /// <summary>What a person wants to hear about. No row means everything is on.</summary>
    public class NotificationPrefs
    {
        [Key, MaxLength(450)] public string UserId { get; set; } = "";
        public bool OrderUpdates { get; set; } = true;
        public bool Offers { get; set; } = true;
        /// <summary>Laundries and admins: new orders, cancellations, ratings, sign-ups.</summary>
        public bool Alerts { get; set; } = true;
        public DateTime? LastOfferUtc { get; set; }
    }

    /// <summary>
    /// Where the laundry's rider is while going to pick up or deliver one order. Only the order's customer sees it,
    /// and the live point is wiped as soon as that trip ends.
    /// </summary>
    public class OrderTrack
    {
        [Key] public Guid OrderId { get; set; }
        /// <summary>pickup or delivery.</summary>
        [MaxLength(10)] public string Leg { get; set; } = "";
        public double? Latitude { get; set; }
        public double? Longitude { get; set; }
        public double? Heading { get; set; }
        public DateTime? AtUtc { get; set; }
        /// <summary>Where the clothes were picked up, so the delivery trip has an ETA without the home address's coordinates.</summary>
        public double? DropLatitude { get; set; }
        public double? DropLongitude { get; set; }
        public DateTime? StartedUtc { get; set; }
    }
}
