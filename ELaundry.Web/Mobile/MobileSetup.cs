using ELaundry.Web.Data;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authorization;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using System.Text.Encodings.Web;

namespace ELaundry.Web.Mobile
{
    public class MobileOptions
    {
        public double PlatformFee { get; set; } = 3;
        public double DeliveryFee { get; set; } = 100;
        /// <summary>Rupees each laundry pays per order, on top of the customer's platform fee. 0 means off.</summary>
        public double VendorFee { get; set; }
        public int TurnaroundHours { get; set; } = 48;
        public bool AutoConfirmEmail { get; set; }
        /// <summary>"Book now" asks for a pickup within this many minutes.</summary>
        public int BookNowMinutes { get; set; } = 60;
        /// <summary>Local hours when "book now" is offered: from this hour up to, not including, the second.</summary>
        public int BookNowFromHour { get; set; } = 7;
        public int BookNowUntilHour { get; set; } = 19;
    }

    public static class PlatformSettingsReader
    {
        public static async Task<PlatformSettings> CurrentSettings(this ApplicationDbContext db, MobileOptions defaults) =>
            await db.PlatformSettings.AsNoTracking().SingleOrDefaultAsync()
            ?? new PlatformSettings { PlatformFee = defaults.PlatformFee, DeliveryFee = defaults.DeliveryFee, VendorFee = defaults.VendorFee };
    }

    public static class MobileSetup
    {
        public static IServiceCollection AddMobileApi(this IServiceCollection services, IConfiguration config)
        {
            services.Configure<MobileOptions>(config.GetSection("Mobile"));
            services.Configure<DetectionOptions>(config.GetSection("ClothesDetection"));
            services.Configure<PushOptions>(config.GetSection("Push"));
            services.AddMemoryCache();
            services.AddHttpClient<Core.RazorpayApi>(c => c.Timeout = TimeSpan.FromSeconds(15));
            services.Configure<Core.FlipkartOptions>(config.GetSection("Flipkart"));
            services.AddHttpClient<Core.Flipkart>(c => c.Timeout = TimeSpan.FromSeconds(8));
            services.AddHostedService<RouteSender>();
            Rewards.NetworkAds = config.GetValue<bool>("Ads:Network");
            services.AddAuthentication()
                .AddScheme<AuthenticationSchemeOptions, MobileTokenHandler>(MobileTokenHandler.SchemeName, null);
            // The Anthropic client reads ANTHROPIC_API_KEY; a key kept in user secrets (Anthropic:ApiKey) is passed on to it.
            if (string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("ANTHROPIC_API_KEY")) && !string.IsNullOrWhiteSpace(config["Anthropic:ApiKey"]))
                Environment.SetEnvironmentVariable("ANTHROPIC_API_KEY", config["Anthropic:ApiKey"]!.Trim());
            if (string.Equals(config["ClothesDetection:Provider"], "Demo", StringComparison.OrdinalIgnoreCase))
            {
                services.AddSingleton<IClothesDetector, DemoClothesDetector>();
                services.AddSingleton<IPriceListReader, DemoPriceListReader>();
            }
            else
            {
                services.AddSingleton<IClothesDetector, ClaudeClothesDetector>();
                services.AddSingleton<IPriceListReader, ClaudePriceListReader>();
            }

            // Push notifications start working once the Firebase project id and service account are set.
            var push = config.GetSection("Push");
            if (!string.IsNullOrWhiteSpace(push["ProjectId"]) && (!string.IsNullOrWhiteSpace(push["ServiceAccountJson"]) || !string.IsNullOrWhiteSpace(push["ServiceAccountFile"])))
            {
                services.AddHttpClient<FcmPushSender>(c => c.Timeout = TimeSpan.FromSeconds(15));
                services.AddSingleton<IPushSender>(s =>
                {
                    try
                    {
                        return s.GetRequiredService<FcmPushSender>();
                    }
                    catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidOperationException or ArgumentException or Newtonsoft.Json.JsonException)
                    {
                        // A wrong key must not take the site down: orders still show in the app while it is open.
                        s.GetRequiredService<ILogger<NoPushSender>>().LogError(e, "Push notifications are off: the Firebase service account could not be read");
                        return new NoPushSender();
                    }
                });
            }
            else services.AddSingleton<IPushSender, NoPushSender>();
            services.AddSingleton<PushQueue>();
            services.AddHostedService(s => s.GetRequiredService<PushQueue>());
            services.AddSingleton<Notifier>();
            services.AddSingleton<NewOrderAlerts>();
            services.AddHostedService(s => s.GetRequiredService<NewOrderAlerts>());
            return services;
        }
    }

    /// <summary>Signs mobile requests in with the opaque token issued by /api/mobile/auth/login.</summary>
    public class MobileTokenHandler : AuthenticationHandler<AuthenticationSchemeOptions>
    {
        public const string SchemeName = "MobileToken";
        private readonly ApplicationDbContext _db;

        public MobileTokenHandler(IOptionsMonitor<AuthenticationSchemeOptions> options, ILoggerFactory logger,
            UrlEncoder encoder, ISystemClock clock, ApplicationDbContext db) : base(options, logger, encoder, clock)
        {
            _db = db;
        }

        public static string Hash(string token) =>
            Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

        protected override async Task<AuthenticateResult> HandleAuthenticateAsync()
        {
            string? header = Request.Headers.Authorization;
            if (header == null || !header.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
                return AuthenticateResult.NoResult();

            var hash = Hash(header[7..].Trim());
            var now = DateTime.UtcNow;
            var userId = await _db.ApiTokens.Where(t => t.TokenHash == hash && t.ExpiresUtc > now)
                .Select(t => t.UserId).SingleOrDefaultAsync();
            if (userId == null) return AuthenticateResult.Fail("Invalid or expired token.");

            // Roles are read on every request so that a removed role takes effect at once.
            var roles = await (from ur in _db.UserRoles
                               join r in _db.Roles on ur.RoleId equals r.Id
                               where ur.UserId == userId
                               select r.Name).ToListAsync();
            var claims = roles.Select(r => new Claim(ClaimTypes.Role, r))
                .Append(new Claim(ClaimTypes.NameIdentifier, userId));
            var principal = new ClaimsPrincipal(new ClaimsIdentity(claims, SchemeName));
            return AuthenticateResult.Success(new AuthenticationTicket(principal, SchemeName));
        }
    }

    public class MobileAuthorizeAttribute : AuthorizeAttribute
    {
        public MobileAuthorizeAttribute() { AuthenticationSchemes = MobileTokenHandler.SchemeName; }
    }
}
