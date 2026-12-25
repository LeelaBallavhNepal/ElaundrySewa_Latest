using ELaundry.Web.Core;
using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.Security.Claims;
using System.Text.Json;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>
    /// App orders paid online. The order waits as "payment pending", where no laundry sees it, until Razorpay itself
    /// says the payment link is paid in full; then it goes to the laundry like any new order. What the app says is never used.
    /// </summary>
    public static class AppPayments
    {
        /// <summary>The payment method of an app order paid online.</summary>
        public const string Online = "Paid online";

        /// <summary>Paid in cash to the laundry, so the platform fee comes from the laundry's wallet. Website orders have no method.</summary>
        public static bool IsCash(string? paymentMethod) => paymentMethod != null && paymentMethod != Online;

        /// <summary>
        /// Razorpay orders paid with the checkout inside the app. They are kept with the website's payment attempts,
        /// marked so the two never mix.
        /// </summary>
        public const string CheckoutSource = "App checkout";

        /// <summary>Payment links that opened in the browser, made by app versions before the checkout inside the app.</summary>
        public const string LinkSource = "App link";

        /// <summary>Not paid yet: the customer can pay, or cancel with nothing to refund.</summary>
        public static readonly OrderStatus[] Unpaid = { OrderStatus.ConfirmOrder, OrderStatus.PaymentFailed };

        /// <summary>The app's payment attempts for an order: Razorpay orders, and links from older app versions.</summary>
        public static IQueryable<OrderDetail> Attempts(ApplicationDbContext db, Guid orderId)
        {
            var id = orderId.ToString();
            return db.OrderDetail.Where(d => d.OrderDetailId == id && (d.PaymentSource == CheckoutSource || d.PaymentSource == LinkSource) && d.RazorPayOrderId != null);
        }

        /// <summary>
        /// Asks Razorpay about the order's payment attempts and, when one is paid in full, sends the order to the laundry.
        /// True when the order is paid. Safe to call any number of times.
        /// </summary>
        public static async Task<bool> Check(ApplicationDbContext db, RazorpayApi razorpay, NewOrderAlerts alerts, Notifier notify, Guid orderId)
        {
            var order = await db.Orders.AsNoTracking().Where(o => o.Id == orderId).Select(o => new { o.OrderStatus, o.Amount, o.PaymentMethod, UserId = o.User.Id }).SingleAsync();
            if (order.PaymentMethod != Online) return false;
            if (!Unpaid.Contains(order.OrderStatus)) return order.OrderStatus != OrderStatus.Cancelled;
            var amount = RazorpayApi.Paise((decimal)order.Amount);
            foreach (var link in await Attempts(db, orderId).OrderByDescending(d => d.CreatedDate).ToListAsync())
            {
                string? paymentId;
                if (link.PaymentSource == CheckoutSource)
                {
                    paymentId = await razorpay.PaymentFor(link.RazorPayOrderId!, amount);
                    if (paymentId == null) continue;
                }
                else
                {
                    var found = await razorpay.Get($"payment_links/{link.RazorPayOrderId}");
                    if (found.GetProperty("status").GetString() != "paid") continue;
                    if (found.GetProperty("amount_paid").GetInt64() != amount) continue;
                    paymentId = PaymentId(found);
                }

                await using var tx = await db.Database.BeginTransactionAsync();
                var now = DateTime.Now;
                // One statement, so two checks at the same moment can't both send the order out.
                var changed = await db.Orders.Where(o => o.Id == orderId && Unpaid.Contains(o.OrderStatus))
                    .ExecuteUpdateAsync(s => s.SetProperty(o => o.OrderStatus, OrderStatus.Confirmed).SetProperty(o => o.LastUpdatedOn, now));
                if (changed == 0) return true;
                link.IsSuccess = true;
                link.PaymentId = paymentId;
                db.OrderEvents.Add(new OrderEvent { Id = Guid.NewGuid(), OrderId = orderId, Status = OrderStatus.Confirmed, At = now, ByUserId = order.UserId });
                await db.SaveChangesAsync();
                await tx.CommitAsync();
                alerts.Queue(orderId);
                await notify.OrderMoved(db, orderId, OrderStatus.Confirmed, order.UserId);
                return true;
            }
            return false;
        }

        private static string? PaymentId(JsonElement link)
        {
            if (!link.TryGetProperty("payments", out var payments) || payments.ValueKind != JsonValueKind.Array) return null;
            foreach (var p in payments.EnumerateArray())
                if (p.TryGetProperty("status", out var s) && s.GetString() == "captured" && p.TryGetProperty("payment_id", out var id))
                    return id.GetString();
            return null;
        }
    }

    [ApiController, Route("api/mobile/orders/{id:guid}/pay"), MobileAuthorize]
    public class MobileOrderPaymentController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly RazorpayApi _razorpay;
        private readonly ILogger<MobileOrderPaymentController> _logger;

        public MobileOrderPaymentController(ApplicationDbContext db, RazorpayApi razorpay, ILogger<MobileOrderPaymentController> logger)
        {
            _db = db;
            _razorpay = razorpay;
            _logger = logger;
        }

        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        /// <summary>
        /// A Razorpay order for the order's total, for the app to pay with Razorpay's checkout inside it.
        /// An unpaid one for the same amount is used again.
        /// </summary>
        [HttpPost]
        public async Task<IActionResult> Start(Guid id)
        {
            var order = await _db.Orders.AsNoTracking().Where(o => o.Id == id && o.User.Id == UserId)
                .Select(o => new { o.OrderStatus, o.Amount, o.PaymentMethod, o.User.FirstName, o.User.LastName, o.User.Email, o.User.PhoneNumber }).SingleOrDefaultAsync();
            if (order == null || order.PaymentMethod != AppPayments.Online) return NotFound(new { message = "Order not found." });
            if (!AppPayments.Unpaid.Contains(order.OrderStatus)) return Conflict(new { message = "This order is already paid or closed." });
            if (!_razorpay.IsSet) return StatusCode(503, new { message = "Online payment isn't ready yet. Choose cash on delivery." });
            var amount = RazorpayApi.Paise((decimal)order.Amount);
            var description = $"Order {OrderView.Number(id)}";
            object Checkout(string razorpayOrder) =>
                new { checkout = _razorpay.Checkout(razorpayOrder, amount, description, $"{order.FirstName} {order.LastName}", order.Email, order.PhoneNumber) };
            try
            {
                foreach (var old in await AppPayments.Attempts(_db, id).Where(d => d.PaymentSource == AppPayments.CheckoutSource)
                             .OrderByDescending(d => d.CreatedDate).Take(3).ToListAsync())
                    if (await _razorpay.IsOpenOrder(old.RazorPayOrderId!, amount)) return Ok(Checkout(old.RazorPayOrderId!));

                var razorpayOrder = await _razorpay.CreateOrder(amount, new { purpose = "order", order = id.ToString() });
                var attempt = new OrderDetail
                {
                    Id = Guid.NewGuid(), RazorPayOrderId = razorpayOrder, OrderDetailId = id.ToString(),
                    PaymentSource = AppPayments.CheckoutSource, CreatedDate = DateTime.Now,
                };
                _db.OrderDetail.Add(attempt);
                _db.Entry(attempt).Property("OrdersId").CurrentValue = id;
                await _db.SaveChangesAsync();
                return Ok(Checkout(razorpayOrder));
            }
            catch (Exception e) when (RazorpayApi.IsGatewayProblem(e))
            {
                _logger.LogError(e, "Could not start the payment for order {Order}.", id);
                return StatusCode(503, new { message = "Couldn't start the payment. Please try again." });
            }
        }

        /// <summary>Asks Razorpay whether the order is paid; returns the order either way.</summary>
        [HttpPost("check")]
        public async Task<IActionResult> Check(Guid id, [FromServices] NewOrderAlerts alerts, [FromServices] Notifier notify)
        {
            if (!await _db.Orders.AnyAsync(o => o.Id == id && o.User.Id == UserId && o.PaymentMethod == AppPayments.Online))
                return NotFound(new { message = "Order not found." });
            try
            {
                await AppPayments.Check(_db, _razorpay, alerts, notify, id);
            }
            catch (Exception e) when (RazorpayApi.IsGatewayProblem(e))
            {
                _logger.LogWarning(e, "Could not check the payment for order {Order}.", id);
                return StatusCode(503, new { message = "Couldn't check the payment. Please try again." });
            }
            var order = await _db.Orders.AsNoTracking().Include(o => o.Items).Include(o => o.Address).Include(o => o.User).SingleAsync(o => o.Id == id);
            return Ok(await OrderView.WithHistory(_db, order, Viewer.Customer));
        }
    }
}
