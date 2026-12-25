using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using System.Text.RegularExpressions;

namespace ELaundry.Web.Mobile
{
    /// <summary>The answers to "Where did you hear about us?" at sign-up, to see which advert brings people.</summary>
    public static class HeardFrom
    {
        public static readonly Dictionary<string, string> Choices = new()
        {
            ["pamphlet"] = "Pamphlet or poster",
            ["friend"] = "A friend or family",
            ["whatsapp"] = "WhatsApp",
            ["social"] = "Instagram or Facebook",
            ["google"] = "Google search or Maps",
            ["laundry"] = "At a laundry shop",
            ["society"] = "My apartment or society",
            ["other"] = "Somewhere else",
        };

        /// <summary>The answer if it is one of the choices, otherwise null.</summary>
        public static string? Clean(string? answer) => answer != null && Choices.ContainsKey(answer.Trim()) ? answer.Trim() : null;
    }

    public class AppSettingsRequest
    {
        [EmailAddress(ErrorMessage = "Enter a valid support email."), StringLength(200)] public string? SupportEmail { get; set; }
        [RegularExpression(@"^\+?[0-9 ]{6,18}$", ErrorMessage = "Enter a valid support phone number.")] public string? SupportPhone { get; set; }
        [RegularExpression(AppSettings.AdUnit, ErrorMessage = AppSettings.AdUnitMessage)] public string? AdRewardedAndroid { get; set; }
        [RegularExpression(AppSettings.AdUnit, ErrorMessage = AppSettings.AdUnitMessage)] public string? AdBannerAndroid { get; set; }
        [RegularExpression(AppSettings.AdUnit, ErrorMessage = AppSettings.AdUnitMessage)] public string? AdRewardedIos { get; set; }
        [RegularExpression(AppSettings.AdUnit, ErrorMessage = AppSettings.AdUnitMessage)] public string? AdBannerIos { get; set; }
        public bool PhotoScan { get; set; }
    }

    /// <summary>Settings the app reads at start (support contact, ad units and photo scanning), set by an admin in the app.</summary>
    [ApiController, Route("api/mobile")]
    public class AppSettings : ControllerBase
    {
        /// <summary>An AdMob ad unit id, or "test" for Google's test ads.</summary>
        public const string AdUnit = @"^(test|ca-app-pub-[0-9]{10,20}/[0-9]{6,12})$";
        public const string AdUnitMessage = "An ad unit looks like ca-app-pub-1234567890123456/1234567890, or type test.";

        private readonly ApplicationDbContext _db;
        private readonly MobileOptions _options;
        private readonly DetectionOptions _detection;
        public AppSettings(ApplicationDbContext db, IOptions<MobileOptions> options, IOptions<DetectionOptions> detection)
        {
            _db = db;
            _options = options.Value;
            _detection = detection.Value;
        }

        /// <summary>For everyone, signed in or not.</summary>
        [HttpGet("app-config")]
        public async Task<IActionResult> Config()
        {
            var s = await _db.CurrentSettings(_options);
            return Ok(new
            {
                supportEmail = Blank(s.SupportEmail),
                supportPhone = Blank(s.SupportPhone),
                ads = new
                {
                    rewarded = new { android = Blank(s.AdRewardedAndroid), ios = Blank(s.AdRewardedIos) },
                    banner = new { android = Blank(s.AdBannerAndroid), ios = Blank(s.AdBannerIos) },
                },
                photoScan = s.PhotoScan,
            });
        }

        [HttpGet("admin/app-settings"), MobileAuthorize(Roles = "Admin")]
        public async Task<IActionResult> Get()
        {
            var s = await _db.CurrentSettings(_options);
            // Demo: the server answers scans with sample items, so the admin is told before turning scanning on.
            var scanner = string.Equals(_detection.Provider, "Demo", StringComparison.OrdinalIgnoreCase) ? "demo" : "claude";
            return Ok(new { s.SupportEmail, s.SupportPhone, s.AdRewardedAndroid, s.AdBannerAndroid, s.AdRewardedIos, s.AdBannerIos, s.PhotoScan, scanner });
        }

        [HttpPost("admin/app-settings"), MobileAuthorize(Roles = "Admin")]
        public async Task<IActionResult> Save(AppSettingsRequest input)
        {
            var s = await _db.PlatformSettings.SingleOrDefaultAsync();
            if (s == null)
            {
                var defaults = await _db.CurrentSettings(_options);
                _db.PlatformSettings.Add(s = new PlatformSettings { PlatformFee = defaults.PlatformFee, DeliveryFee = defaults.DeliveryFee, VendorFee = defaults.VendorFee });
            }
            s.SupportEmail = Blank(input.SupportEmail);
            s.SupportPhone = Blank(input.SupportPhone) is string phone ? Regex.Replace(phone, @"\s+", " ") : null;
            s.AdRewardedAndroid = Blank(input.AdRewardedAndroid);
            s.AdBannerAndroid = Blank(input.AdBannerAndroid);
            s.AdRewardedIos = Blank(input.AdRewardedIos);
            s.AdBannerIos = Blank(input.AdBannerIos);
            s.PhotoScan = input.PhotoScan;
            s.UpdatedOn = DateTime.Now;
            s.UpdatedBy = User.FindFirstValue(ClaimTypes.NameIdentifier);
            await _db.SaveChangesAsync();
            return await Get();
        }

        /// <summary>How many people chose each answer to "Where did you hear about us?", in all and in the last 30 days.</summary>
        [HttpGet("admin/heard-from"), MobileAuthorize(Roles = "Admin")]
        public async Task<IActionResult> Sources()
        {
            var since = DateTime.Now.AddDays(-30);
            var result = new List<object>();
            foreach (var laundry in new[] { false, true })
            {
                var counts = await ClientList.Query(_db, laundry).GroupBy(u => u.HeardFrom)
                    .Select(g => new { g.Key, Total = g.Count(), Recent = g.Count(u => u.JoinedOn >= since) }).ToListAsync();
                result.Add(new
                {
                    who = laundry ? "laundries" : "customers",
                    sources = HeardFrom.Choices.Select(c => new
                    {
                        key = c.Key,
                        label = c.Value,
                        total = counts.SingleOrDefault(x => x.Key == c.Key)?.Total ?? 0,
                        last30 = counts.SingleOrDefault(x => x.Key == c.Key)?.Recent ?? 0,
                    }),
                    notAsked = counts.Where(x => x.Key == null || !HeardFrom.Choices.ContainsKey(x.Key)).Sum(x => x.Total),
                });
            }
            return Ok(result);
        }

        private static string? Blank(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();
    }
}
