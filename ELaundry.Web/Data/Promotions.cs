using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Data
{
    /// <summary>
    /// What the customer's home page shows besides laundry: Flipkart picks, outfit combos, deals, the friends' game and ads.
    /// One row; until the admin saves it these defaults apply.
    /// </summary>
    public class PromoSettings
    {
        public int Id { get; set; } = 1;

        /// <summary>"Complete the look": products that go with the clothes a customer sends for washing.</summary>
        public bool PicksOn { get; set; } = true;
        public bool CombosOn { get; set; } = true;
        public bool DealsOn { get; set; } = true;

        /// <summary>A banner for a game, by default the friends' game Relic Hunt.</summary>
        public bool GameOn { get; set; } = true;
        [MaxLength(80)] public string GameTitle { get; set; } = "Relic Hunt: Last Hunter";
        [MaxLength(200)] public string? GameText { get; set; } = "Hunt for lost relics in this adventure game by our friends.";
        /// <summary>The App Store page, opened on iPhones (and on Android when there is no Play Store link).</summary>
        [MaxLength(1000)] public string? GameLink { get; set; } = "https://apps.apple.com/in/app/relic-hunt-last-hunter/id6843889605";
        [MaxLength(1000)] public string? GameAndroidLink { get; set; }

        /// <summary>AdMob banners in the customer app. The app also needs its ad unit (see the app's README).</summary>
        public bool AppAdsOn { get; set; } = true;
        /// <summary>AdSense on the website's home page. The site also needs AdSense:Client in its settings.</summary>
        public bool WebAdsOn { get; set; } = true;

        public DateTime? UpdatedOn { get; set; }
        [MaxLength(450)] public string? UpdatedBy { get; set; }
    }
}
