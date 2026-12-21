using ELaundry.Web.Data;
using ELaundry.Web.Hubs;
using ELaundry.Web.Mobile;
using Microsoft.AspNetCore.Identity.UI.Services;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using static ELaundry.Web.Data.Enums;

#nullable enable
namespace ELaundry.Web.Core
{
    public enum PaymentResult
    {
        Paid,
        NotPaid,
        /// <summary>Razorpay could not be asked, so the order must not be changed or charged again yet.</summary>
        Unknown
    }

    public record Checkout(string Key, string OrderId, long OrderAmount, string Currency);

    /// <summary>
    /// Razorpay payments for website orders. What the browser says about an amount or a result is never used:
    /// the amount comes from the order, and an order counts as paid only when Razorpay itself says so.
    /// </summary>
    public class WebsitePayments
    {
        /// <summary>The customer can still change the order or pay for it.</summary>
        public static readonly OrderStatus[] Open = { OrderStatus.InProgress, OrderStatus.PendingAddress, OrderStatus.ConfirmOrder, OrderStatus.PaymentFailed };
        private const string Currency = "INR";

        private readonly ApplicationDbContext _db;
        private readonly HttpClient _http;
        private readonly IConfiguration _config;
        private readonly IEmailSender _email;
        private readonly IHubContext<NotificationHub> _hub;
        private readonly ILogger<WebsitePayments> _logger;
        private readonly NewOrderAlerts _alerts;

        public WebsitePayments(ApplicationDbContext db, HttpClient http, IConfiguration config, IEmailSender email,
            IHubContext<NotificationHub> hub, ILogger<WebsitePayments> logger, NewOrderAlerts alerts)
        {
            _alerts = alerts;
            _db = db;
            _http = http;
            _config = config;
            _email = email;
            _hub = hub;
            _logger = logger;
        }

        /// <summary>False when this copy of the site has no usable Razorpay keys, so online payment can't start.</summary>
        public bool IsReady => RazorpayKeys.Read(_config) != null;

        /// <summary>Gets the payment window's details for an order. The order must be open and unpaid.</summary>
        public async Task<Checkout?> Start(Orders order)
        {
            try
            {
                var amount = Paise(order.Amount);
                var key = (RazorpayKeys.Read(_config, out var problem) ?? throw new HttpRequestException(problem)).Key;
                var last = await Attempts(order.Id).OrderByDescending(a => a.CreatedDate).FirstOrDefaultAsync();
                if (last != null)
                {
                    var old = await Find($"orders/{last.RazorPayOrderId}");
                    // After a change to the clothes the old payment request has the wrong amount.
                    if (old is JsonElement o && o.GetProperty("amount").GetInt64() == amount && o.GetProperty("status").GetString() != "paid")
                        return new Checkout(key, last.RazorPayOrderId!, amount, Currency);
                }

                var created = await Send(HttpMethod.Post, "orders", new { amount, currency = Currency, receipt = order.Id.ToString() });
                var id = created.GetProperty("id").GetString()!;
                var attempt = new OrderDetail { RazorPayOrderId = id, OrderDetailId = order.Id.ToString(), CreatedDate = DateTime.Now };
                _db.OrderDetail.Add(attempt);
                _db.Entry(attempt).Property("OrdersId").CurrentValue = order.Id;
                await _db.SaveChangesAsync();
                return new Checkout(key, id, amount, Currency);
            }
            catch (Exception e) when (IsGatewayProblem(e))
            {
                _logger.LogError(e, "Could not start the payment for order {Order}.", order.Id);
                return null;
            }
        }

        /// <summary>Asks Razorpay whether the order is paid and, if so, sends it for pickup. Safe to call any number of times.</summary>
        public async Task<PaymentResult> Confirm(Guid orderId, string siteUrl)
        {
            var order = await _db.Orders.AsNoTracking().Include(o => o.User).Include(o => o.Items).SingleAsync(o => o.Id == orderId);
            if (!Open.Contains(order.OrderStatus)) return PaymentResult.Paid;
            try
            {
                foreach (var attempt in await Attempts(orderId).ToListAsync())
                {
                    var payments = await Find($"orders/{attempt.RazorPayOrderId}/payments");
                    if (payments == null) continue;
                    foreach (var payment in payments.Value.GetProperty("items").EnumerateArray())
                    {
                        var status = payment.GetProperty("status").GetString();
                        if (status is not ("authorized" or "captured")) continue;

                        var id = payment.GetProperty("id").GetString()!;
                        var amount = payment.GetProperty("amount").GetInt64();
                        if (amount != Paise(order.Amount) || payment.GetProperty("currency").GetString() != Currency)
                        {
                            // The order was changed while an older payment window was still open.
                            // Razorpay returns authorized payments that are never captured; captured ones need a refund.
                            _logger.LogWarning("Payment {Payment} ({Status}) does not match the amount of order {Order}.", id, status, orderId);
                            continue;
                        }
                        // Authorized only reserves the money, so collect it before the laundry starts.
                        if (status == "authorized")
                            await Send(HttpMethod.Post, $"payments/{id}/capture", new { amount, currency = Currency });
                        return await MarkPaid(order, attempt, id, siteUrl);
                    }
                }
                return PaymentResult.NotPaid;
            }
            catch (Exception e) when (IsGatewayProblem(e))
            {
                _logger.LogError(e, "Could not check the payment for order {Order}.", orderId);
                return PaymentResult.Unknown;
            }
        }

        private async Task<PaymentResult> MarkPaid(Orders order, OrderDetail attempt, string paymentId, string siteUrl)
        {
            // One statement, so two checks at the same moment can't both send the order out.
            var changed = await _db.Orders.Where(o => o.Id == order.Id && Open.Contains(o.OrderStatus) && o.Amount == order.Amount)
                .ExecuteUpdateAsync(s => s.SetProperty(o => o.OrderStatus, OrderStatus.ForPickup).SetProperty(o => o.LastUpdatedOn, DateTime.Now));
            if (changed == 0)
                return await _db.Orders.AnyAsync(o => o.Id == order.Id && !Open.Contains(o.OrderStatus)) ? PaymentResult.Paid : PaymentResult.Unknown;

            attempt.IsSuccess = true;
            attempt.PaymentId = paymentId;
            attempt.Code = attempt.PaymentFailureDescription = attempt.PaymentFailureReason = attempt.PaymentFailureStep = null;
            attempt.CreatedDate = DateTime.Now;
            _db.Entry(attempt).Property("OrdersId").CurrentValue = order.Id;
            await _db.SaveChangesAsync();

            try
            {
                _alerts.Queue(order.Id); // laundries' phones
                await _hub.Clients.Group("Riders").SendAsync("ReceiveNotification", "New order booked!");
                string H(string? s) => WebUtility.HtmlEncode(s);
                if (!string.IsNullOrEmpty(order.User.Email))
                    await _email.SendEmailAsync(order.User.Email, "[eLaundry Sewa] Order Successful",
                        $"Hi {H(order.User.FirstName)} {H(order.User.LastName)}, <br> Thank you for choosing <b>eLaundry Sewa</b>, we have received your order and " +
                        $"is ready for pickup. <br/>We will contact you on your provided number:<b>{H(order.User.PhoneNumber)}</b>. <br>Below are your Order Details:<br>" +
                        $"Total Items: {order.Items.Sum(i => i.ItemCount)}<br>" +
                        $"Grand Total: {order.Amount}<br>" +
                        $"Paid On: {attempt.CreatedDate}<br>" +
                        $"Click <a href='{H(siteUrl)}/Identity/Account/Manage/OrdersList?orderId={order.Id}'>here</a> to view full details for this order.<br><br>Regards,<br>eLaundry Sewa");
            }
            catch (Exception e)
            {
                _logger.LogError(e, "Order {Order} is paid, but its message could not be sent.", order.Id);
            }
            return PaymentResult.Paid;
        }

        private IQueryable<OrderDetail> Attempts(Guid orderId)
        {
            var id = orderId.ToString();
            return _db.OrderDetail.Where(a => a.OrderDetailId == id && a.RazorPayOrderId != null);
        }

        private static long Paise(double rupees) => (long)Math.Round(rupees * 100);

        /// <summary>Null if this Razorpay account has no such order, which happens after changing from test to live keys.</summary>
        private async Task<JsonElement?> Find(string path)
        {
            try
            {
                return await Send(HttpMethod.Get, path);
            }
            catch (HttpRequestException e) when (e.StatusCode is HttpStatusCode.BadRequest or HttpStatusCode.NotFound)
            {
                _logger.LogWarning("Razorpay does not know {Path}.", path);
                return null;
            }
        }

        private async Task<JsonElement> Send(HttpMethod method, string path, object? body = null)
        {
            var keys = RazorpayKeys.Read(_config, out var problem) ?? throw new HttpRequestException(problem);

            using var request = new HttpRequestMessage(method, $"{_config["Razorpay:ApiUrl"] ?? "https://api.razorpay.com"}/v1/{path}");
            request.Headers.Authorization = new AuthenticationHeaderValue("Basic", Convert.ToBase64String(Encoding.UTF8.GetBytes($"{keys.Key}:{keys.Secret}")));
            if (body != null) request.Content = JsonContent.Create(body);
            using var response = await _http.SendAsync(request);
            response.EnsureSuccessStatusCode();
            return await response.Content.ReadFromJsonAsync<JsonElement>();
        }

        private static bool IsGatewayProblem(Exception e) =>
            e is HttpRequestException or TaskCanceledException or JsonException or KeyNotFoundException or InvalidOperationException;
    }
}
