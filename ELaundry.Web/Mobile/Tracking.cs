using ELaundry.Web.Data;
using Microsoft.EntityFrameworkCore;
using System.ComponentModel.DataAnnotations;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    public class LocationRequest
    {
        [Required, Range(-90, 90)] public double? Latitude { get; set; }
        [Required, Range(-180, 180)] public double? Longitude { get; set; }
        [Range(0, 360)] public double? Heading { get; set; }
    }

    /// <summary>Live order tracking: where the rider is during a trip, and roughly when they arrive.</summary>
    public static class Tracking
    {
        /// <summary>A point older than this is not shown: the rider's phone has stopped sending.</summary>
        public static readonly TimeSpan Fresh = TimeSpan.FromMinutes(3);

        /// <summary>Rough speed on Sikkim's hill roads, and how much longer roads are than a straight line.</summary>
        public const double KmPerHour = 18, RoadFactor = 1.4;

        public record TrackFacts(Guid Id, OrderStatus Status, bool AtCounter, string? ServicerId, DateTime? PickupFrom, DateTime? PickupTo, DateTime? DeliveryFrom, DateTime? DeliveryTo);

        public static string? LegOf(OrderStatus? status) => status switch
        {
            OrderStatus.ForPickup => "pickup",
            OrderStatus.InDelivery => "delivery",
            _ => null,
        };

        /// <summary>Starts a trip. False when it had already started, so the customer isn't told twice.</summary>
        public static async Task<bool> Start(ApplicationDbContext db, Guid id, string leg, LocationRequest? at)
        {
            var t = await Row(db, id);
            var started = t.Leg == leg && t.StartedUtc != null;
            t.Leg = leg;
            t.StartedUtc ??= DateTime.UtcNow;
            if (at?.Latitude != null && at.Longitude != null) (t.Latitude, t.Longitude, t.Heading, t.AtUtc) = (at.Latitude, at.Longitude, at.Heading, DateTime.UtcNow);
            await Save(db);
            return !started;
        }

        public static async Task Save(ApplicationDbContext db, Guid id, string leg, LocationRequest at)
        {
            var t = await Row(db, id);
            if (t.Leg != leg) (t.Leg, t.StartedUtc) = (leg, null);
            t.StartedUtc ??= DateTime.UtcNow;
            (t.Latitude, t.Longitude, t.Heading, t.AtUtc) = (at.Latitude, at.Longitude, at.Heading, DateTime.UtcNow);
            await Save(db);
        }

        public static async Task Pin(ApplicationDbContext db, Guid id, LocationRequest at)
        {
            var t = await Row(db, id);
            (t.DropLatitude, t.DropLongitude) = (at.Latitude, at.Longitude);
            await Save(db);
        }

        private static async Task<OrderTrack> Row(ApplicationDbContext db, Guid id)
        {
            var t = await db.OrderTracks.SingleOrDefaultAsync(t => t.OrderId == id);
            if (t == null) db.OrderTracks.Add(t = new OrderTrack { OrderId = id });
            return t;
        }

        private static async Task Save(ApplicationDbContext db)
        {
            try
            {
                await db.SaveChangesAsync();
            }
            catch (DbUpdateException)
            {
                // Two points at the same moment for a new trip: the other one was saved.
                db.ChangeTracker.Clear();
            }
        }

        /// <summary>
        /// Called inside the order's status change. The live point is wiped when a trip ends; the place where the clothes
        /// were picked up is kept for the delivery trip's arrival time; the whole row goes when the order ends.
        /// </summary>
        public static async Task TripEnded(ApplicationDbContext db, Guid id, OrderStatus to)
        {
            if (to is OrderStatus.Completed or OrderStatus.Cancelled)
            {
                await db.OrderTracks.Where(t => t.OrderId == id).ExecuteDeleteAsync();
                return;
            }
            var t = await db.OrderTracks.SingleOrDefaultAsync(t => t.OrderId == id);
            if (t == null) return;
            if (to == OrderStatus.PickedUp && t.DropLatitude == null && t.AtUtc > DateTime.UtcNow - Fresh)
                (t.DropLatitude, t.DropLongitude) = (t.Latitude, t.Longitude);
            (t.Latitude, t.Longitude, t.Heading, t.AtUtc, t.StartedUtc, t.Leg) = (null, null, null, null, null, LegOf(to) ?? "");
            await db.SaveChangesAsync();
        }

        public static double Km(double lat1, double lng1, double lat2, double lng2)
        {
            static double Rad(double d) => d * Math.PI / 180;
            var a = Math.Pow(Math.Sin(Rad(lat2 - lat1) / 2), 2) + Math.Cos(Rad(lat1)) * Math.Cos(Rad(lat2)) * Math.Pow(Math.Sin(Rad(lng2 - lng1) / 2), 2);
            return 6371 * 2 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a));
        }

        /// <summary>Minutes by road, rounded up, with a couple of minutes for parking and stairs.</summary>
        public static int Minutes(double km) => (int)Math.Ceiling(km * RoadFactor / KmPerHour * 60) + 2;

        public static async Task<Dictionary<string, object?>> View(ApplicationDbContext db, TrackFacts o)
        {
            var t = await db.OrderTracks.AsNoTracking().SingleOrDefaultAsync(t => t.OrderId == o.Id);
            var leg = o.AtCounter ? null : LegOf(o.Status);
            var live = leg != null && t?.Leg == leg && t.Latitude != null && t.AtUtc > DateTime.UtcNow - Fresh;
            var shop = o.ServicerId == null ? null
                : await db.Shops.AsNoTracking().Where(s => s.LaundryId == o.ServicerId).Select(s => new { s.Name, s.Latitude, s.Longitude, s.Phone }).SingleOrDefaultAsync();
            int? eta = null;
            if (live && t!.DropLatitude != null)
                eta = Minutes(Km(t.Latitude!.Value, t.Longitude!.Value, t.DropLatitude.Value, t.DropLongitude!.Value));
            var (from, until) = leg == "pickup" ? (o.PickupFrom, o.PickupTo) : (o.DeliveryFrom, o.DeliveryTo);
            return new()
            {
                ["status"] = o.Status.ToString(),
                ["leg"] = leg,
                ["onTheWay"] = leg != null && t?.Leg == leg && t.StartedUtc != null,
                ["rider"] = live ? new { lat = t!.Latitude, lng = t.Longitude, heading = t.Heading, at = DateTime.SpecifyKind(t.AtUtc!.Value, DateTimeKind.Utc) } : null,
                ["home"] = t?.DropLatitude == null ? null : new { lat = t.DropLatitude, lng = t.DropLongitude },
                ["shop"] = shop?.Latitude == null ? null : new { name = shop.Name, lat = shop.Latitude, lng = shop.Longitude },
                ["etaMinutes"] = eta,
                ["windowFrom"] = from,
                ["windowTo"] = until,
                // The app asks again sooner while the rider is moving.
                ["refreshSeconds"] = live ? 5 : leg != null ? 15 : 30,
            };
        }
    }
}
