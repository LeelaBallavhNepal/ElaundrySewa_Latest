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

        /// <summary>Payment links are kept with the website's payment attempts, marked so the two never mix.</summary>
        public const string LinkSource = "App link";

        /// <summary>Not paid yet: the customer can pay, or cancel with nothing to refund.</summary>
        public static readonly OrderStatus[] Unpaid = { OrderStatus.ConfirmOrder, OrderStatus.PaymentFailed };

        public static IQueryable<OrderDetail> Links(ApplicationDbContext db, Guid orderId)
        {
            var id = orderId.ToString();
            return db.OrderDetail.Where(d => d.OrderDetailId == id && d.PaymentSource == LinkSource && d.RazorPayOrderId != null);
        }

        /// <summary>
        /// Asks Razorpay about the order's payment links and, when one is paid in full, sends the order to the laundry.
        /// True when the order is paid. Safe to call any number of times.
        /// </summary>
        public static async Task<bool> Check(ApplicationDbContext db, RazorpayApi razorpay, NewOrderAlerts alerts, Notifier notify, Guid orderId)
        {
            var order = await db.Orders.AsNoTracking().Where(o => o.Id == orderId).Select(o => new { o.OrderStatus, o.Amount, o.PaymentMethod, UserId = o.User.Id }).SingleAsync();
            if (order.PaymentMethod != Online) return false;
            if (!Unpaid.Contains(order.OrderStatus)) return order.OrderStatus != OrderStatus.Cancelled;
            foreach (var link in await Links(db, orderId).OrderByDescending(d => d.CreatedDate).ToListAsync())
            {
                var found = await razorpay.Get($"payment_links/{link.RazorPayOrderId}");
                if (found.GetProperty("status").GetString() != "paid") continue;
                if (found.GetProperty("amount_paid").GetInt64() != RazorpayApi.Paise((decimal)order.Amount)) continue;
                var paymentId = PaymentId(found);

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

        /// <summary>A Razorpay payment page for the order's total. An unpaid link for the same amount is used again.</summary>
        [HttpPost]
        public async Task<IActionResult> Start(Guid id)
        {
            var order = await _db.Orders.AsNoTracking().Where(o => o.Id == id && o.User.Id == UserId)
                .Select(o => new { o.OrderStatus, o.Amount, o.PaymentMethod, o.User.FirstName, o.User.LastName, o.User.Email, o.User.PhoneNumber }).SingleOrDefaultAsync();
            if (order == null || order.PaymentMethod != AppPayments.Online) return NotFound(new { message = "Order not found." });
            if (!AppPayments.Unpaid.Contains(order.OrderStatus)) return Conflict(new { message = "This order is already paid or closed." });
            if (!_razorpay.IsSet) return StatusCode(503, new { message = "Online payment isn't ready yet. Choose cash on delivery." });
            var amount = RazorpayApi.Paise((decimal)order.Amount);
            try
            {
                foreach (var old in await AppPayments.Links(_db, id).Where(d => d.Code != null).OrderByDescending(d => d.CreatedDate).Take(3).ToListAsync())
                {
                    var known = await _razorpay.Get($"payment_links/{old.RazorPayOrderId}");
                    if (known.GetProperty("status").GetString() == "created" && known.GetProperty("amount").GetInt64() == amount)
                        return Ok(new { url = old.Code });
                }
                var link = await _razorpay.Post("payment_links", new
                {
                    amount,
                    currency = "INR",
                    accept_partial = false,
                    description = $"eLaundrySewa order {OrderView.Number(id)}",
                    reference_id = "o" + Guid.NewGuid().ToString("N")[..30],
                    expire_by = DateTimeOffset.UtcNow.AddDays(1).ToUnixTimeSeconds(),
                    customer = new
                    {
                        name = $"{order.FirstName} {order.LastName}".Trim(),
                        email = string.IsNullOrWhiteSpace(order.Email) ? null : order.Email,
                        contact = string.IsNullOrWhiteSpace(order.PhoneNumber) ? null : order.PhoneNumber,
                    },
                    notify = new { sms = false, email = false },
                    reminder_enable = false,
                    notes = new { purpose = "order", order = id.ToString() },
                });
                var url = link.GetProperty("short_url").GetString();
                if (!Uri.TryCreate(url, UriKind.Absolute, out var parsed) || parsed.Scheme != "https")
                    throw new InvalidOperationException("Razorpay sent no https payment link.");
                var attempt = new OrderDetail
                {
                    Id = Guid.NewGuid(), RazorPayOrderId = link.GetProperty("id").GetString(), OrderDetailId = id.ToString(),
                    PaymentSource = AppPayments.LinkSource, Code = url, CreatedDate = DateTime.Now,
                };
                _db.OrderDetail.Add(attempt);
                _db.Entry(attempt).Property("OrdersId").CurrentValue = id;
                await _db.SaveChangesAsync();
                return Ok(new { url });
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
