using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using System.Text.Json;

namespace ELaundry.Web.Core
{
    /// <summary>
    /// The Flipkart affiliate account. Keep both values in user secrets (Flipkart:AffiliateId, Flipkart:Token)
    /// or environment variables, never in appsettings or the code.
    /// </summary>
    public class FlipkartOptions
    {
        /// <summary>The tracking id (affid) from the affiliate dashboard. Without it, links earn nothing.</summary>
        public string? AffiliateId { get; set; }
        /// <summary>The API token. Without it the app shows categories rather than live products and prices.</summary>
        public string? Token { get; set; }
        public string ApiBase { get; set; } = "https://affiliate-api.flipkart.net/affiliate";
        /// <summary>How long a search or deal list is reused. Flipkart's own feed links last 10 hours; prices change, so keep this short.</summary>
        public int CacheMinutes { get; set; } = 60;
    }

    /// <summary>A product as Flipkart serves it. Prices are shown as Flipkart gives them, never changed.</summary>
    public record FlipkartProduct(string Id, string Title, string? Image, string Link, double? Price, double? Mrp, string? Brand);

    /// <summary>Flipkart affiliate links and, when the API token is set, live products.</summary>
    /// <remarks>
    /// Only fixed search words from our own lists are sent to Flipkart. Nothing about a customer or their orders is
    /// sent, and links carry only "elaundry" and the place on the page as sub-ids, never a customer's id.
    /// </remarks>
    public class Flipkart
    {
        private readonly HttpClient _http;
        private readonly IMemoryCache _cache;
        private readonly FlipkartOptions _options;
        private readonly ILogger<Flipkart> _log;

        public Flipkart(HttpClient http, IMemoryCache cache, IOptions<FlipkartOptions> options, ILogger<Flipkart> log)
        {
            _http = http;
            _cache = cache;
            _options = options.Value;
            _log = log;
        }

        public bool HasAffiliateId => !string.IsNullOrWhiteSpace(_options.AffiliateId);
        public bool HasToken => HasAffiliateId && !string.IsNullOrWhiteSpace(_options.Token);

        public static bool IsFlipkart(Uri uri)
        {
            var host = uri.Host.ToLowerInvariant();
            return host == "flipkart.com" || host.EndsWith(".flipkart.com");
        }

        /// <summary>A Flipkart search, as a link that opens in the Flipkart app when it is installed.</summary>
        public string SearchLink(string words, string place) =>
            Link($"https://www.flipkart.com/search?q={Uri.EscapeDataString(words)}", place);

        /// <summary>
        /// Turns a Flipkart page into a tracked deep link: dl.flipkart.com/dl/... with our affid and sub-ids.
        /// Flipkart tracks orders in its app only through these deep links. Other links come back unchanged.
        /// </summary>
        public string Link(string url, string place) => MakeLink(url, place, _options.AffiliateId);

        public static string MakeLink(string url, string place, string? affiliateId)
        {
            if (!Uri.TryCreate(url, UriKind.Absolute, out var uri) || !IsFlipkart(uri) || uri.Scheme != "https") return url;
            var path = uri.AbsolutePath;
            if (string.IsNullOrWhiteSpace(affiliateId))
                return url; // Without an affiliate id there is nothing to track, so the plain page is fine.
            if (!path.StartsWith("/dl/", StringComparison.OrdinalIgnoreCase) && path != "/dl") path = "/dl" + path;
            var query = Microsoft.AspNetCore.WebUtilities.QueryHelpers.ParseQuery(uri.Query)
                .Where(q => q.Key is not ("affid" or "affExtParam1" or "affExtParam2"))
                .ToDictionary(q => q.Key, q => (string?)q.Value.ToString());
            query["affid"] = affiliateId.Trim();
            query["affExtParam1"] = "elaundry";
            query["affExtParam2"] = place;
            return Microsoft.AspNetCore.WebUtilities.QueryHelpers.AddQueryString("https://dl.flipkart.com" + path, query);
        }

        /// <summary>Up to <paramref name="count"/> products for fixed search words. Empty without the API token or when Flipkart fails.</summary>
        public Task<List<FlipkartProduct>> Search(string words, int count, string place)
        {
            if (!HasToken) return Task.FromResult(new List<FlipkartProduct>());
            count = Math.Clamp(count, 1, 10); // Flipkart returns at most 10 per search
            return Cached($"flipkart:search:{count}:{words}", async () =>
            {
                var url = $"{_options.ApiBase}/1.0/search.json?query={Uri.EscapeDataString(words)}&resultCount={count}";
                using var json = await Get(url);
                return json == null ? null : ReadProducts(json.RootElement, place);
            });
        }

        /// <summary>Flipkart's deals of the day. Empty without the API token or when Flipkart fails.</summary>
        public Task<List<FlipkartProduct>> DealsOfTheDay(string place)
        {
            if (!HasToken) return Task.FromResult(new List<FlipkartProduct>());
            return Cached("flipkart:dotd", async () =>
            {
                using var json = await Get($"{_options.ApiBase}/offers/v1/dotd/json");
                return json == null ? null : ReadDeals(json.RootElement, place);
            });
        }

        private async Task<List<FlipkartProduct>> Cached(string key, Func<Task<List<FlipkartProduct>?>> load)
        {
            if (_cache.TryGetValue(key, out List<FlipkartProduct>? hit) && hit != null) return hit;
            var found = await load();
            // A failure is remembered for a few minutes so a Flipkart outage doesn't slow every home page.
            _cache.Set(key, found ?? new(), TimeSpan.FromMinutes(found == null ? 5 : _options.CacheMinutes));
            return found ?? new();
        }

        private async Task<JsonDocument?> Get(string url)
        {
            try
            {
                using var request = new HttpRequestMessage(HttpMethod.Get, url);
                request.Headers.Add("Fk-Affiliate-Id", _options.AffiliateId!.Trim());
                request.Headers.Add("Fk-Affiliate-Token", _options.Token!.Trim());
                using var response = await _http.SendAsync(request);
                if (!response.IsSuccessStatusCode)
                {
                    _log.LogWarning("Flipkart affiliate API answered {Status} for {Path}", (int)response.StatusCode, new Uri(url).AbsolutePath);
                    return null;
                }
                return await JsonDocument.ParseAsync(await response.Content.ReadAsStreamAsync());
            }
            catch (Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException)
            {
                _log.LogWarning(e, "Flipkart affiliate API failed for {Path}", new Uri(url).AbsolutePath);
                return null;
            }
        }

        /// <summary>Reads products[].productBaseInfoV1 from a search answer.</summary>
        public List<FlipkartProduct> ReadProducts(JsonElement root, string place)
        {
            var found = new List<FlipkartProduct>();
            if (!root.TryGetProperty("products", out var products) || products.ValueKind != JsonValueKind.Array) return found;
            foreach (var p in products.EnumerateArray())
            {
                if (!p.TryGetProperty("productBaseInfoV1", out var info)) continue;
                var id = Text(info, "productId");
                var title = Text(info, "title");
                var url = Text(info, "productUrl");
                if (id == null || title == null || url == null) continue;
                if (info.TryGetProperty("inStock", out var stock) && stock.ValueKind == JsonValueKind.False) continue;
                string? image = null;
                if (info.TryGetProperty("imageUrls", out var images) && images.ValueKind == JsonValueKind.Object)
                    image = Text(images, "400x400") ?? Text(images, "200x200") ?? images.EnumerateObject().Select(i => i.Value.GetString()).FirstOrDefault(i => i != null);
                found.Add(new FlipkartProduct(id, title, Safe(image), Link(url, place),
                    Amount(info, "flipkartSpecialPrice") ?? Amount(info, "flipkartSellingPrice"), Amount(info, "maximumRetailPrice"), Text(info, "productBrand")));
            }
            return found;
        }

        /// <summary>Reads dotdList[] from a deals-of-the-day answer.</summary>
        public List<FlipkartProduct> ReadDeals(JsonElement root, string place)
        {
            var found = new List<FlipkartProduct>();
            if (!root.TryGetProperty("dotdList", out var deals) || deals.ValueKind != JsonValueKind.Array) return found;
            foreach (var d in deals.EnumerateArray())
            {
                var title = Text(d, "title");
                var url = Text(d, "url");
                if (title == null || url == null) continue;
                if (Text(d, "availability") is string a && !a.Equals("LIVE", StringComparison.OrdinalIgnoreCase)) continue;
                string? image = null;
                if (d.TryGetProperty("imageUrls", out var images) && images.ValueKind == JsonValueKind.Array)
                    image = images.EnumerateArray().Select(i => Text(i, "url")).FirstOrDefault(i => i != null);
                var description = Text(d, "description");
                found.Add(new FlipkartProduct(url, description == null ? title : $"{title}: {description}", Safe(image), Link(url, place), null, null, null));
            }
            return found;
        }

        private static string? Text(JsonElement e, string name) =>
            e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(v.GetString()) ? v.GetString() : null;

        private static double? Amount(JsonElement e, string name) =>
            e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Object && v.TryGetProperty("amount", out var a) && a.TryGetDouble(out var d) && d > 0 ? d : null;

        /// <summary>Pictures load in the app, so only https ones are passed on.</summary>
        private static string? Safe(string? url) =>
            Uri.TryCreate(url, UriKind.Absolute, out var u) && u.Scheme == "https" ? url : null;
    }
}
