using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>Everything on the platform, for the admin only.</summary>
    [ApiController, Route("api/mobile/admin/dashboard"), MobileAuthorize(Roles = "Admin")]
    public class AdminDashboardController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public AdminDashboardController(ApplicationDbContext db) { _db = db; }

        [HttpGet]
        public async Task<IActionResult> Get()
        {
            var today = DateTime.Today;
            var orders = _db.Orders.AsNoTracking().Where(o => !Dashboards.NotPlaced.Contains(o.OrderStatus));
            var laundries = ClientList.Query(_db, laundry: true);
            var month = await Dashboards.Month(_db, ReportFor.Admin, null);
            var recent = await orders.Include(o => o.Items).Include(o => o.Address).Include(o => o.User).OrderByDescending(o => o.OrderedOn).Take(5).ToListAsync();
            return Ok(new
            {
                ordersToday = await orders.CountAsync(o => o.OrderedOn >= today),
                incomeMonth = month["income"],
                salesMonth = month["total"],
                customers = await ClientList.Query(_db, laundry: false).CountAsync(),
                laundries = await laundries.CountAsync(u => u.IsActive),
                waitingLaundries = await laundries.CountAsync(u => !u.IsActive),
                openShops = await Shops.Open(_db).CountAsync(),
                steps = await Dashboards.Steps(orders),
                recent = recent.Select(o =>
                {
                    var view = OrderView.From(o, Viewer.Browsing);
                    view["customer"] = $"{o.User.FirstName} {o.User.LastName}".Trim();
                    return view;
                }),
            });
        }
    }

    /// <summary>A laundry's own orders and earnings, never anyone else's.</summary>
    [Route("api/mobile/shop/dashboard")]
    public class LaundryDashboardController : LaundryController
    {
        public LaundryDashboardController(ApplicationDbContext db, IOptions<MobileOptions> options) : base(db, options) { }

        [HttpGet]
        public async Task<IActionResult> Get()
        {
            var now = DateTime.Now;
            var tomorrow = now.Date.AddDays(1);
            var shop = await Shops.OwnShop(Db, UserId);
            var mine = Db.Orders.AsNoTracking().Where(o => o.ServicerId == UserId);
            var open = mine.Where(o => o.OrderStatus != OrderStatus.Completed && o.OrderStatus != OrderStatus.Cancelled);
            var month = await Dashboards.Month(Db, ReportFor.Laundry, UserId);
            var todayReport = (Dictionary<string, object?>)await Reports.Build(Db, now, now, ReportFor.Laundry, UserId);
            var wallet = await VendorWallet.State(Db, Options, UserId);
            return Ok(new
            {
                name = shop.Name, logo = Shops.LogoUrl(shop.LaundryId, shop.LogoVersion), open = shop.IsOpen,
                newOrders = wallet.CanTakeOrders ? await Dashboards.Available(Db, UserId).CountAsync() : 0,
                wallet = new { on = wallet.On, balance = wallet.Balance, fee = wallet.Fee, ordersLeft = wallet.OrdersLeft, canTakeOrders = wallet.CanTakeOrders },
                late = await open.CountAsync(o => o.DeliveryTo < now),
                dueToday = await open.CountAsync(o => o.DeliveryTo >= now && o.DeliveryFrom < tomorrow),
                pickupsToday = await open.CountAsync(o => o.OrderStatus == OrderStatus.ForPickup && o.PickupFrom < tomorrow),
                earnedToday = todayReport["earnings"],
                earnedMonth = month["earnings"],
                steps = await Dashboards.Steps(mine),
            });
        }
    }

    public static class Dashboards
    {
        /// <summary>Website carts that were never paid for.</summary>
        public static readonly OrderStatus[] NotPlaced = { OrderStatus.InProgress, OrderStatus.PendingAddress, OrderStatus.ConfirmOrder, OrderStatus.PaymentFailed };

        /// <summary>Orders this laundry could accept.</summary>
        public static IQueryable<Orders> Available(ApplicationDbContext db, string laundryId) =>
            db.Orders.AsNoTracking().Where(o => o.ServicerId == null && o.Address != null && (o.ShopId == null || o.ShopId == laundryId)
                && (o.OrderStatus == OrderStatus.Confirmed || o.OrderStatus == OrderStatus.ForPickup));

        /// <summary>How many orders are at each step, leaving out finished ones.</summary>
        public static async Task<object> Steps(IQueryable<Orders> orders)
        {
            var counts = await orders.GroupBy(o => o.OrderStatus).Select(g => new { g.Key, Count = g.Count() }).ToDictionaryAsync(g => g.Key, g => g.Count);
            int N(params OrderStatus[] s) => s.Sum(x => counts.GetValueOrDefault(x));
            return new
            {
                placed = N(OrderStatus.Confirmed), pickup = N(OrderStatus.ForPickup), cleaning = N(OrderStatus.PickedUp, OrderStatus.Washing),
                ready = N(OrderStatus.Ready), delivery = N(OrderStatus.InDelivery),
            };
        }

        public static async Task<Dictionary<string, object?>> Month(ApplicationDbContext db, ReportFor audience, string? userId)
        {
            var today = DateTime.Today;
            return (Dictionary<string, object?>)await Reports.Build(db, new DateTime(today.Year, today.Month, 1), today, audience, userId);
        }
    }
}
