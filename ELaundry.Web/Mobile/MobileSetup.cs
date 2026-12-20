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
        public int TurnaroundHours { get; set; } = 48;
        public bool AutoConfirmEmail { get; set; }
    }

    public static class PlatformSettingsReader
    {
        public static async Task<PlatformSettings> CurrentSettings(this ApplicationDbContext db, MobileOptions defaults) =>
            await db.PlatformSettings.AsNoTracking().SingleOrDefaultAsync()
            ?? new PlatformSettings { PlatformFee = defaults.PlatformFee, DeliveryFee = defaults.DeliveryFee };
    }

    public static class MobileSetup
    {
        public static IServiceCollection AddMobileApi(this IServiceCollection services, IConfiguration config)
        {
            services.Configure<MobileOptions>(config.GetSection("Mobile"));
            services.Configure<DetectionOptions>(config.GetSection("ClothesDetection"));
            services.AddMemoryCache();
            services.AddHttpClient<Core.RazorpayApi>(c => c.Timeout = TimeSpan.FromSeconds(15));
            services.AddHostedService<RouteSender>();
            services.AddAuthentication()
                .AddScheme<AuthenticationSchemeOptions, MobileTokenHandler>(MobileTokenHandler.SchemeName, null);
            if (string.Equals(config["ClothesDetection:Provider"], "Demo", StringComparison.OrdinalIgnoreCase))
                services.AddSingleton<IClothesDetector, DemoClothesDetector>();
            else
                services.AddSingleton<IClothesDetector, ClaudeClothesDetector>();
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
