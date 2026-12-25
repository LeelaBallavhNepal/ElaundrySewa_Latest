using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;

namespace ELaundry.Web.Core
{
    /// <summary>Calls to Razorpay with the server's keys, for app payments, wallet top-ups and Route transfers.</summary>
    public class RazorpayApi
    {
        private readonly HttpClient _http;
        private readonly IConfiguration _config;

        public RazorpayApi(HttpClient http, IConfiguration config)
        {
            _http = http;
            _config = config;
        }

        /// <summary>False when the keys are missing, so the app can say top-ups aren't ready instead of failing.</summary>
        public bool IsSet => RazorpayKeys.Read(_config) != null;

        public static long Paise(decimal rupees) => (long)Math.Round(rupees * 100);

        /// <summary>Makes a Razorpay order the app pays inside itself with Razorpay's checkout. Returns its id, order_...</summary>
        public async Task<string> CreateOrder(long amount, object notes)
        {
            var order = await Post("orders", new { amount, currency = "INR", receipt = "r" + Guid.NewGuid().ToString("N")[..30], notes });
            var id = order.GetProperty("id").GetString();
            return string.IsNullOrEmpty(id) ? throw new InvalidOperationException("Razorpay sent no order id.") : id;
        }

        /// <summary>True when a Razorpay order for exactly this amount is still waiting to be paid, so it can be opened again.</summary>
        public async Task<bool> IsOpenOrder(string orderId, long amount)
        {
            var order = await Get($"orders/{orderId}");
            return order.GetProperty("status").GetString() != "paid" && order.GetProperty("amount").GetInt64() == amount;
        }

        /// <summary>
        /// The id of the payment for the whole amount on a Razorpay order, or null while it is unpaid.
        /// A payment that is only authorized reserves the money, so it is collected first.
        /// </summary>
        public async Task<string?> PaymentFor(string orderId, long amount)
        {
            var payments = await Get($"orders/{orderId}/payments");
            foreach (var p in payments.GetProperty("items").EnumerateArray())
            {
                var status = p.GetProperty("status").GetString();
                if (status is not ("authorized" or "captured")) continue;
                if (p.GetProperty("amount").GetInt64() != amount || p.GetProperty("currency").GetString() != "INR") continue;
                var id = p.GetProperty("id").GetString()!;
                if (status == "authorized") await Post($"payments/{id}/capture", new { amount, currency = "INR" });
                return id;
            }
            return null;
        }

        /// <summary>
        /// What the app needs to open Razorpay's checkout inside it. The customer's own phone and email are filled in,
        /// so Razorpay doesn't ask for them. The key id is the public half of the pair; the secret never leaves the server.
        /// </summary>
        public object Checkout(string orderId, long amount, string description, string? name, string? email, string? phone) => new
        {
            key = (RazorpayKeys.Read(_config, out var problem) ?? throw new HttpRequestException(problem)).Key,
            order = orderId,
            amount,
            currency = "INR",
            name = "eLaundry Sewa",
            description,
            prefill = new { name = string.IsNullOrWhiteSpace(name) ? null : name.Trim(), email = string.IsNullOrWhiteSpace(email) ? null : email.Trim(), contact = Contact(phone) },
        };

        /// <summary>A phone number as Razorpay wants it, +91 and ten digits for India; null if there is none.</summary>
        public static string? Contact(string? phone)
        {
            var digits = new string((phone ?? "").Where(char.IsAsciiDigit).ToArray());
            if (digits.Length == 12 && digits.StartsWith("91") || digits.Length == 11 && digits.StartsWith('0')) digits = digits[^10..];
            return digits.Length switch
            {
                10 => "+91" + digits,
                > 10 and <= 15 => "+" + digits,
                _ => null,
            };
        }

        public Task<JsonElement> Get(string path) => Send(HttpMethod.Get, path);
        public Task<JsonElement> Post(string path, object body) => Send(HttpMethod.Post, path, body);

        private async Task<JsonElement> Send(HttpMethod method, string path, object? body = null)
        {
            var keys = RazorpayKeys.Read(_config, out var problem) ?? throw new HttpRequestException(problem);
            using var request = new HttpRequestMessage(method, $"{_config["Razorpay:ApiUrl"] ?? "https://api.razorpay.com"}/v1/{path}");
            request.Headers.Authorization = new AuthenticationHeaderValue("Basic",
                Convert.ToBase64String(Encoding.UTF8.GetBytes($"{keys.Key}:{keys.Secret}")));
            if (body != null) request.Content = JsonContent.Create(body);
            using var response = await _http.SendAsync(request);
            if (!response.IsSuccessStatusCode)
                throw new HttpRequestException($"Razorpay answered {(int)response.StatusCode}: {Shorten(await response.Content.ReadAsStringAsync())}", null, response.StatusCode);
            return await response.Content.ReadFromJsonAsync<JsonElement>();
        }

        private static string Shorten(string text) => text.Length > 200 ? text[..200] : text;

        /// <summary>Errors that mean Razorpay could not be asked or answered oddly, as opposed to a bug here.</summary>
        public static bool IsGatewayProblem(Exception e) =>
            e is HttpRequestException or TaskCanceledException or JsonException or KeyNotFoundException or InvalidOperationException;

        public static bool IsNotFound(Exception e) => e is HttpRequestException { StatusCode: HttpStatusCode.NotFound or HttpStatusCode.BadRequest };
    }
}
