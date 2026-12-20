using ELaundry.Web.Data;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Identity.UI.Services;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.Extensions.Options;
using System.Globalization;
using System.Net;
using System.Text;

namespace ELaundry.Web.Mobile
{
    /// <summary>Emails and phone numbers as sign-in names.</summary>
    public static class Contact
    {
        /// <summary>Digits only, without India's country code or a leading 0. Null if it isn't a phone number.</summary>
        public static string? Phone(string? text)
        {
            text = text?.Trim() ?? "";
            if (text.Any(c => !char.IsAsciiDigit(c) && !"+-() ".Contains(c))) return null;
            var digits = new string(text.Where(char.IsAsciiDigit).ToArray());
            if (digits.Length == 12 && digits.StartsWith("91") || digits.Length == 11 && digits.StartsWith("0")) digits = digits[^10..];
            return digits.Length is >= 10 and <= 15 ? digits : null;
        }

        /// <summary>Accounts made from a phone number have it as their username.</summary>
        public static async Task<ApplicationUser?> FindByLogin(this UserManager<ApplicationUser> users, string login)
        {
            login = login.Trim();
            return await users.FindByEmailAsync(login) ?? (Phone(login) is string phone ? await users.FindByNameAsync(phone) : null);
        }
    }

    public class InviteTokenOptions : DataProtectionTokenProviderOptions
    {
        public InviteTokenOptions() { Name = InviteTokenProvider.ProviderName; TokenLifespan = TimeSpan.FromDays(7); }
    }

    /// <summary>Longer-lived than the other account links, because it arrives with an invoice.</summary>
    public class InviteTokenProvider : DataProtectorTokenProvider<ApplicationUser>
    {
        public const string ProviderName = "Invite";
        public const string Purpose = "CreatePassword";

        public InviteTokenProvider(IDataProtectionProvider protection, IOptions<InviteTokenOptions> options,
            ILogger<DataProtectorTokenProvider<ApplicationUser>> logger) : base(protection, options, logger) { }
    }

    public static class Invites
    {
        /// <summary>
        /// Only an account that nobody can sign in to yet gets a link. Staff can see the link,
        /// so one for an account in use would let them take it over.
        /// </summary>
        public static async Task<bool> CanInvite(this UserManager<ApplicationUser> users, ApplicationUser user) =>
            user.PasswordHash == null && (await users.GetLoginsAsync(user)).Count == 0;

        public static async Task<string?> InviteLink(this UserManager<ApplicationUser> users, ApplicationUser user, HttpRequest request)
        {
            if (!await users.CanInvite(user)) return null;
            var token = await users.GenerateUserTokenAsync(user, InviteTokenProvider.ProviderName, InviteTokenProvider.Purpose);
            var code = WebEncoders.Base64UrlEncode(Encoding.UTF8.GetBytes(token));
            return $"{request.Scheme}://{request.Host}/CreatePassword?userId={Uri.EscapeDataString(user.Id)}&code={code}";
        }

        /// <summary>The account, if the link is genuine, unused and not expired.</summary>
        public static async Task<ApplicationUser?> Invited(this UserManager<ApplicationUser> users, string? userId, string? code)
        {
            if (string.IsNullOrEmpty(userId) || string.IsNullOrEmpty(code)) return null;
            string token;
            try { token = Encoding.UTF8.GetString(WebEncoders.Base64UrlDecode(code)); }
            catch (FormatException) { return null; }
            var user = await users.FindByIdAsync(userId);
            return user != null && await users.CanInvite(user)
                && await users.VerifyUserTokenAsync(user, InviteTokenProvider.ProviderName, InviteTokenProvider.Purpose, token) ? user : null;
        }
    }

    /// <summary>The message a customer gets for an order taken at a laundry's counter.</summary>
    public class Invoice
    {
        private static readonly CultureInfo India = CultureInfo.GetCultureInfo("en-IN");
        private readonly Orders _order;
        private readonly Shop _shop;
        private readonly string? _link;

        public Invoice(Orders order, Shop shop, string? link) { _order = order; _shop = shop; _link = link; }

        private string Username => _order.User.UserName!;

        private string Number => OrderView.Number(_order.Id);
        private static string Rs(double amount) => "Rs. " + amount.ToString("#,##0.##", India);
        private static string When(DateTime? from, DateTime? to) => from == null ? "-" : $"{from:ddd d MMM yyyy}, {from:h tt} to {to:h tt}";

        private IEnumerable<(string Name, double Amount)> Lines => _order.Items
            .Select(i => ($"{i.ItemCount} x {i.ItemName ?? i.ItemType}", i.ItemCount * i.ItemPrice))
            .Concat(_order.PlatformFee > 0 ? new[] { ("Platform fee", _order.PlatformFee) } : Array.Empty<(string, double)>());

        private IEnumerable<(string Name, string Value)> Details => new (string, string)[]
        {
            ("Ready", When(_order.DeliveryFrom, _order.DeliveryTo)),
            ("Collect from", string.Join(", ", new[] { _shop.Name, _shop.Area, _shop.Phone }.Where(s => s != null))),
            ("Payment", _order.PaymentMethod!),
        };

        public string Subject => $"[eLaundry Sewa] Invoice {Number} from {_shop.Name}";

        public string Text()
        {
            var s = new StringBuilder();
            s.AppendLine($"Hello {_order.User.FirstName}, we have received your clothes.").AppendLine();
            s.AppendLine($"Invoice {Number}, {_order.OrderedOn:d MMM yyyy}");
            foreach (var (name, amount) in Lines) s.AppendLine($"{name}: {Rs(amount)}");
            s.AppendLine($"Total: {Rs(_order.Amount)}").AppendLine();
            foreach (var (name, value) in Details) s.AppendLine($"{name}: {value}");
            s.AppendLine().AppendLine($"Your username: {Username}");
            if (_link != null) s.AppendLine("Create your password (link works once, for 7 days):").AppendLine(_link);
            else s.AppendLine("Sign in to the eLaundrySewa app to follow your order.");
            return s.ToString().Replace("\r\n", "\n").TrimEnd();
        }

        public string Html()
        {
            static string H(string s) => WebUtility.HtmlEncode(s);
            const string cell = "padding:8px 0;border-bottom:1px solid #E9E1D2";
            var s = new StringBuilder();
            s.Append("<div style=\"font-family:Segoe UI,Arial,sans-serif;max-width:560px;margin:auto;color:#0F1D36\">")
             .Append("<div style=\"background:#0F1D36;color:#F8F4EC;padding:20px 24px;font-size:22px\">eLaundry<span style=\"color:#C6A15B\">Sewa</span></div>")
             .Append("<div style=\"padding:24px\">")
             .Append($"<p>Hello {H(_order.User.FirstName)}, we have received your clothes.</p>")
             .Append($"<h2 style=\"margin:20px 0 4px\">Invoice {Number}</h2><p style=\"margin:0 0 12px;color:#52657A\">{_order.OrderedOn:d MMM yyyy}</p>")
             .Append("<table style=\"width:100%;border-collapse:collapse\">");
            foreach (var (name, amount) in Lines) s.Append($"<tr><td style=\"{cell}\">{H(name)}</td><td style=\"{cell};text-align:right\">{Rs(amount)}</td></tr>");
            s.Append($"<tr><td style=\"padding:12px 0\"><b>Total</b></td><td style=\"padding:12px 0;text-align:right\"><b>{Rs(_order.Amount)}</b></td></tr></table>")
             .Append("<table style=\"width:100%;margin:12px 0 20px\">");
            foreach (var (name, value) in Details) s.Append($"<tr><td style=\"padding:4px 12px 4px 0;color:#52657A;vertical-align:top\">{name}</td><td>{H(value)}</td></tr>");
            s.Append($"</table><p>Your username: <b>{H(Username)}</b></p>");
            if (_link != null)
                s.Append($"<p><a href=\"{H(_link)}\" style=\"display:inline-block;background:#0F1D36;color:#F8F4EC;padding:12px 22px;border-radius:8px;text-decoration:none\">Create your password</a></p>")
                 .Append("<p style=\"color:#52657A\">The link works once, for 7 days. Then sign in to the eLaundrySewa app to follow your order.</p>");
            else s.Append("<p>Sign in to the eLaundrySewa app to follow your order.</p>");
            return s.Append("</div></div>").ToString();
        }

        /// <summary>Returns whether it was sent. The order stands either way.</summary>
        public async Task<bool> Email(IEmailSender sender, ILogger logger)
        {
            if (string.IsNullOrEmpty(_order.User.Email)) return false;
            try
            {
                await sender.SendEmailAsync(_order.User.Email, Subject, Html()).WaitAsync(TimeSpan.FromSeconds(12));
                return true;
            }
            catch (Exception e)
            {
                logger.LogError(e, "Invoice for order {Order} could not be emailed", _order.Id);
                return false;
            }
        }
    }
}
