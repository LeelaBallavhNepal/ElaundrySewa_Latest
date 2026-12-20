using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;

namespace ELaundry.Web.Core
{
    /// <summary>Calls to Razorpay with the server's keys, for wallet top-ups and Route transfers.</summary>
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
        public bool IsSet => !string.IsNullOrEmpty(_config["Razorpay:API_Key"]) && !string.IsNullOrEmpty(_config["Razorpay:Secret"]);

        public static long Paise(decimal rupees) => (long)Math.Round(rupees * 100);

        public Task<JsonElement> Get(string path) => Send(HttpMethod.Get, path);
        public Task<JsonElement> Post(string path, object body) => Send(HttpMethod.Post, path, body);

        private async Task<JsonElement> Send(HttpMethod method, string path, object? body = null)
        {
            if (!IsSet) throw new HttpRequestException("The Razorpay keys are not set. See README.md.");
            using var request = new HttpRequestMessage(method, $"{_config["Razorpay:ApiUrl"] ?? "https://api.razorpay.com"}/v1/{path}");
            request.Headers.Authorization = new AuthenticationHeaderValue("Basic",
                Convert.ToBase64String(Encoding.UTF8.GetBytes($"{_config["Razorpay:API_Key"]}:{_config["Razorpay:Secret"]}")));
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
