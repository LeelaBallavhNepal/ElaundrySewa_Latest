using ELaundry.Web.Data;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Identity.UI.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using System.Text.Encodings.Web;

namespace ELaundry.Web.Mobile
{
    public class RegisterRequest
    {
        [Required, StringLength(60)] public string FirstName { get; set; } = "";
        [Required, StringLength(60)] public string LastName { get; set; } = "";
        /// <summary>Optional: without one, the phone number is the username and signs in.</summary>
        [EmailAddress, StringLength(256)] public string? Email { get; set; }
        [Required, RegularExpression(@"^\+?[0-9 ]{10,15}$", ErrorMessage = "Enter a valid phone number.")] public string Phone { get; set; } = "";
        [Required, StringLength(100, MinimumLength = 6)] public string Password { get; set; } = "";
        /// <summary>True to apply as a laundry partner or rider. An admin has to approve it.</summary>
        public bool Servicer { get; set; }
        /// <summary>A friend's code, for customers. Both get coins once the first order is delivered.</summary>
        [StringLength(20)] public string? ReferralCode { get; set; }
        /// <summary>Where they heard about us: one of HeardFrom.Choices, or empty.</summary>
        [StringLength(20)] public string? HeardFrom { get; set; }
    }

    public class LoginRequest
    {
        [Required] public string Email { get; set; } = "";
        [Required] public string Password { get; set; } = "";
    }

    [ApiController, Route("api/mobile")]
    public class MobileAccountController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly UserManager<ApplicationUser> _users;
        private readonly RoleManager<IdentityRole> _roles;
        private readonly IEmailSender _email;
        private readonly MobileOptions _options;
        private readonly ILogger<MobileAccountController> _logger;

        public MobileAccountController(ApplicationDbContext db, UserManager<ApplicationUser> users, RoleManager<IdentityRole> roles,
            IEmailSender email, IOptions<MobileOptions> options, ILogger<MobileAccountController> logger)
        {
            _db = db; _users = users; _roles = roles; _email = email; _options = options.Value; _logger = logger;
        }

        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier);

        [HttpPost("auth/register")]
        public async Task<IActionResult> Register(RegisterRequest input)
        {
            var email = string.IsNullOrWhiteSpace(input.Email) ? null : input.Email.Trim();
            var phone = Contact.Phone(input.Phone);
            if (phone == null) return BadRequest(new { message = "Enter a valid phone number." });
            if (email != null && await _users.FindByEmailAsync(email) is ApplicationUser taken)
                return Conflict(new { message = taken.PasswordHash == null
                    ? "We already have an account for this email. Use the password link in your invoice, or ask us for a new one."
                    : "This email is already registered. Sign in instead." });
            // Without an email the phone number signs in, so it has to be unique.
            if (email == null && (await _users.FindByNameAsync(phone) != null
                || await _db.Users.AnyAsync(u => u.PhoneNumber == phone || u.PhoneNumber == input.Phone.Trim())))
                return Conflict(new { message = "This phone number is already registered. Sign in instead, or add your email." });

            // A wrong friend's code is pointed out before the account exists, so they can fix it and keep their coins.
            ApplicationUser? referrer = null;
            var code = input.Servicer ? "" : Referrals.Clean(input.ReferralCode);
            if (code.Length > 0)
            {
                referrer = await _db.Users.SingleOrDefaultAsync(u => u.ReferralCode == code);
                if (Referrals.Check(referrer, "") is string problem) return BadRequest(new { message = problem, code = "referral-code" });
            }

            var user = new ApplicationUser
            {
                FirstName = input.FirstName.Trim(),
                LastName = input.LastName.Trim(),
                Email = email,
                UserName = email ?? phone,
                PhoneNumber = phone,
                IsActive = !input.Servicer,
                // With no email there is nothing to confirm.
                EmailConfirmed = email == null || _options.AutoConfirmEmail,
                ReferredById = referrer?.Id,
                HeardFrom = Mobile.HeardFrom.Clean(input.HeardFrom),
                JoinedOn = DateTime.Now,
            };
            var result = await _users.CreateAsync(user, input.Password);
            if (!result.Succeeded)
                return BadRequest(new { message = string.Join(" ", result.Errors.Select(e => e.Description)) });

            if (input.Servicer)
            {
                if (!await _roles.RoleExistsAsync("Provider")) await _roles.CreateAsync(new IdentityRole("Provider"));
                await _users.AddToRoleAsync(user, "Provider");
                await HttpContext.RequestServices.GetRequiredService<Notifier>().LaundrySignedUp(_db, $"{user.FirstName} {user.LastName}".Trim());
            }

            if (!user.EmailConfirmed) await SendConfirmation(user);
            return Ok(new { needsEmailConfirmation = !user.EmailConfirmed });
        }

        [HttpPost("auth/login")]
        public async Task<IActionResult> Login(LoginRequest input)
        {
            var wrong = Unauthorized(new { message = "Wrong email, phone number or password." });
            var user = await _users.FindByLogin(input.Email);
            if (user == null) return wrong;
            if (ClientAccess.IsBlocked(user))
                return StatusCode(403, new { message = "This account is blocked. Contact eLaundrySewa." });
            if (await _users.IsLockedOutAsync(user))
                return StatusCode(429, new { message = "Too many attempts. Try again in a few minutes." });
            if (!await _users.CheckPasswordAsync(user, input.Password))
            {
                await _users.AccessFailedAsync(user);
                return wrong;
            }
            await _users.ResetAccessFailedCountAsync(user);
            if (!user.EmailConfirmed)
            {
                await SendConfirmation(user);
                return StatusCode(403, new { message = "Confirm your email first. We've sent you a new link." });
            }
            if (await _users.GetTwoFactorEnabledAsync(user))
                return StatusCode(403, new { message = "This account uses two-step sign-in, which the app doesn't support yet. Use the website." });

            var token = WebEncoders.Base64UrlEncode(RandomNumberGenerator.GetBytes(32));
            var now = DateTime.UtcNow;
            _db.ApiTokens.RemoveRange(_db.ApiTokens.Where(t => t.UserId == user.Id && t.ExpiresUtc < now));
            _db.ApiTokens.Add(new ApiToken
            {
                Id = Guid.NewGuid(), UserId = user.Id, TokenHash = MobileTokenHandler.Hash(token), CreatedUtc = now, ExpiresUtc = now.AddDays(30),
            });
            await _db.SaveChangesAsync();
            return Ok(new { token, user = await Describe(user) });
        }

        [HttpPost("auth/logout"), MobileAuthorize]
        public async Task<IActionResult> Logout()
        {
            var hash = MobileTokenHandler.Hash(Request.Headers.Authorization.ToString()[7..].Trim());
            _db.ApiTokens.RemoveRange(_db.ApiTokens.Where(t => t.TokenHash == hash));
            await _db.SaveChangesAsync();
            return NoContent();
        }

        [HttpGet("me"), MobileAuthorize]
        public async Task<IActionResult> Me() => Ok(await Describe(await _users.FindByIdAsync(UserId)));

        private async Task<object> Describe(ApplicationUser user)
        {
            var roles = await _users.GetRolesAsync(user);
            var role = roles.Contains("Admin") ? "admin" : roles.Contains("Provider") || roles.Contains("Rider") ? "servicer" : "customer";
            return new { user.FirstName, user.LastName, user.Email, phone = user.PhoneNumber, role, approved = role != "servicer" || user.IsActive, premium = user.IsPremium };
        }

        private async Task SendConfirmation(ApplicationUser user)
        {
            if (string.IsNullOrEmpty(user.Email)) return;
            var code = WebEncoders.Base64UrlEncode(Encoding.UTF8.GetBytes(await _users.GenerateEmailConfirmationTokenAsync(user)));
            var url = Url.Page("/Account/ConfirmEmail", null, new { area = "Identity", userId = user.Id, code }, Request.Scheme);
            try
            {
                await _email.SendEmailAsync(user.Email, "[eLaundry Sewa] Confirm your email",
                    $"Please confirm your account by <a href='{HtmlEncoder.Default.Encode(url!)}'>clicking here</a>.");
            }
            catch (Exception e)
            {
                // Signing in sends a fresh link, so a mail failure must not lose the new account.
                _logger.LogError(e, "Confirmation email could not be sent");
            }
        }
    }
}
