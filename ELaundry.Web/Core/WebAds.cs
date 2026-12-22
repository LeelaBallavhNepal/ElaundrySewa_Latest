using ELaundry.Web.Data;
using ELaundry.Web.Mobile;
using Microsoft.AspNetCore.Mvc;
using System.Text.RegularExpressions;

namespace ELaundry.Web.Core
{
    /// <summary>
    /// Google AdSense on the website and the ads.txt files Google checks. Set AdSense:Client (ca-pub-...) and
    /// AdSense:HomeSlot (the ad unit's data-ad-slot number) once the AdSense account is approved, and AdMob:PublisherId
    /// (pub-...) for the app's app-ads.txt. With none set, no ad code is sent to browsers.
    /// </summary>
    public static partial class WebAds
    {
        [GeneratedRegex(@"^ca-pub-\d{10,20}$")] private static partial Regex ClientPattern();
        [GeneratedRegex(@"^\d{5,20}$")] private static partial Regex SlotPattern();
        [GeneratedRegex(@"^pub-\d{10,20}$")] private static partial Regex PublisherPattern();

        public static string? Client(IConfiguration config) =>
            config["AdSense:Client"]?.Trim() is string c && ClientPattern().IsMatch(c) ? c : null;

        public static string? HomeSlot(IConfiguration config) =>
            config["AdSense:HomeSlot"]?.Trim() is string s && SlotPattern().IsMatch(s) ? s : null;

        /// <summary>The pub-... id for app-ads.txt: AdMob's own if set, otherwise the AdSense one (one Google account has one).</summary>
        public static string? AppPublisher(IConfiguration config) =>
            config["AdMob:PublisherId"]?.Trim() is string p && PublisherPattern().IsMatch(p) ? p : Client(config)?[3..];

        /// <summary>Google's line for ads.txt and app-ads.txt. f08c47fec0942fa0 is Google's own fixed id.</summary>
        public static string Line(string publisher) => $"google.com, {publisher}, DIRECT, f08c47fec0942fa0\n";

        public static async Task<bool> WebOn(ApplicationDbContext db) => (await MobileShopPicksController.Settings(db)).WebAdsOn;
    }

    [ApiController]
    public class AdsTxtController : ControllerBase
    {
        private readonly IConfiguration _config;
        public AdsTxtController(IConfiguration config) { _config = config; }

        [HttpGet("/ads.txt")]
        public IActionResult AdsTxt() => WebAds.Client(_config) is string c ? Content(WebAds.Line(c[3..]), "text/plain") : NotFound();

        /// <summary>AdMob checks this on the developer website named in the app's store listing.</summary>
        [HttpGet("/app-ads.txt")]
        public IActionResult AppAdsTxt() => WebAds.AppPublisher(_config) is string p ? Content(WebAds.Line(p), "text/plain") : NotFound();
    }
}
