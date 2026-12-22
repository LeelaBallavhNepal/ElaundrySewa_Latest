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

        /// <summary>
        /// "Games by our friends": the admin's game links (Offers, kind App, style game), each shown at a quiet moment,
        /// such as while clothes are being washed, one at a time.
        /// </summary>
        public bool GameOn { get; set; } = true;

        /// <summary>AdMob banners in the customer app. The app also needs its ad unit (see the app's README).</summary>
        public bool AppAdsOn { get; set; } = true;
        /// <summary>AdSense on the website's home page. The site also needs AdSense:Client in its settings.</summary>
        public bool WebAdsOn { get; set; } = true;

        public DateTime? UpdatedOn { get; set; }
        [MaxLength(450)] public string? UpdatedBy { get; set; }
    }
}
