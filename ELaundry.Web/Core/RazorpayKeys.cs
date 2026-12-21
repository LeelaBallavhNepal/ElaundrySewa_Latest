namespace ELaundry.Web.Core
{
    /// <summary>
    /// The server's Razorpay key pair, from user secrets on a developer's PC or environment variables on a server.
    /// Razorpay:Mode ("Test" or "Live") says which kind of key this copy of the site may use, so live money can't
    /// move while developing. Development sets it to "Test" in appsettings.Development.json.
    /// </summary>
    public record RazorpayKeys(string Key, string Secret)
    {
        public const string TestPrefix = "rzp_test_";
        public const string LivePrefix = "rzp_live_";

        public bool IsTest => Key.StartsWith(TestPrefix, StringComparison.Ordinal);

        /// <summary>The usable pair, or null with the reason it can't be used.</summary>
        public static RazorpayKeys? Read(IConfiguration config, out string? problem)
        {
            var key = config["Razorpay:API_Key"]?.Trim();
            var secret = config["Razorpay:Secret"]?.Trim();
            if (string.IsNullOrEmpty(key) || string.IsNullOrEmpty(secret))
            {
                problem = "The Razorpay keys are not set (Razorpay:API_Key and Razorpay:Secret). See \"Keys and passwords\" in README.md.";
                return null;
            }
            if (!key.StartsWith(TestPrefix, StringComparison.Ordinal) && !key.StartsWith(LivePrefix, StringComparison.Ordinal))
            {
                problem = $"Razorpay:API_Key should start with {TestPrefix} or {LivePrefix}. Copy the Key Id from the Razorpay Dashboard again.";
                return null;
            }
            var keys = new RazorpayKeys(key, secret);
            var mode = config["Razorpay:Mode"]?.Trim();
            if (string.Equals(mode, "Test", StringComparison.OrdinalIgnoreCase) && !keys.IsTest)
            {
                problem = $"Razorpay:Mode is Test here, so only test keys ({TestPrefix}...) are used. Put your test Key Id and Key Secret in user secrets.";
                return null;
            }
            if (string.Equals(mode, "Live", StringComparison.OrdinalIgnoreCase) && keys.IsTest)
            {
                problem = $"Razorpay:Mode is Live here, so only live keys ({LivePrefix}...) are used.";
                return null;
            }
            problem = null;
            return keys;
        }

        public static RazorpayKeys? Read(IConfiguration config) => Read(config, out _);

        /// <summary>Says once at startup whether payments will work, without showing the keys.</summary>
        public static void LogState(IConfiguration config, IHostEnvironment env, ILogger logger)
        {
            var keys = Read(config, out var problem);
            if (keys == null)
                logger.LogWarning("Razorpay is off: {Problem} Website payments and laundry wallet top-ups won't work until this is fixed.", problem);
            else if (keys.IsTest && !env.IsDevelopment())
                logger.LogWarning("Razorpay is using TEST keys in {Environment}. No real money will be collected.", env.EnvironmentName);
            else
                logger.LogInformation("Razorpay is on with {Mode} keys.", keys.IsTest ? "test" : "live");
        }
    }
}
