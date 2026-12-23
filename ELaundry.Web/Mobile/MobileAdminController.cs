using ELaundry.Web.Data;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>Blocking uses Identity's lockout with a far-off end, so the website refuses the account too.</summary>
    public static class ClientAccess
    {
        public static bool IsBlocked(ApplicationUser user) => user.LockoutEnd > DateTimeOffset.UtcNow.AddYears(10);
    }

    public static class ClientList
    {
        public static readonly string[] LaundryRoles = { "Provider", "Rider" };

        /// <summary>Laundries or customers. Admins are never included.</summary>
        public static IQueryable<ApplicationUser> Query(ApplicationDbContext db, bool laundry)
        {
            var roles = from ur in db.UserRoles join r in db.Roles on ur.RoleId equals r.Id select new { ur.UserId, r.Name };
            return db.Users.Where(u => !roles.Any(r => r.UserId == u.Id && r.Name == "Admin")
                && roles.Any(r => r.UserId == u.Id && LaundryRoles.Contains(r.Name)) == laundry);
        }

        public static async Task<List<object>> Describe(ApplicationDbContext db, List<ApplicationUser> users, bool laundry)
        {
            var ids = users.Select(u => u.Id).ToList();
            var done = db.Orders.Where(o => o.OrderStatus == OrderStatus.Completed);
            var totals = laundry
                ? await done.Where(o => ids.Contains(o.ServicerId!)).GroupBy(o => o.ServicerId!)
                    .Select(g => new { g.Key, Orders = g.Count(), Total = g.Sum(o => o.Amount) }).ToDictionaryAsync(g => g.Key)
                : await done.Where(o => ids.Contains(o.User.Id)).GroupBy(o => o.User.Id)
                    .Select(g => new { g.Key, Orders = g.Count(), Total = g.Sum(o => o.Amount) }).ToDictionaryAsync(g => g.Key);
            var external = await db.UserLogins.Where(l => ids.Contains(l.UserId)).Select(l => l.UserId).ToListAsync();
            return users.Select(u => (object)new
            {
                u.Id, name = $"{u.FirstName} {u.LastName}".Trim(), u.Email, phone = u.PhoneNumber, username = u.UserName, laundry,
                active = laundry ? u.IsActive : !ClientAccess.IsBlocked(u),
                premium = u.IsPremium, u.MarginPercent,
                needsPassword = u.PasswordHash == null && !external.Contains(u.Id),
                orders = totals.GetValueOrDefault(u.Id)?.Orders ?? 0,
                total = totals.GetValueOrDefault(u.Id)?.Total ?? 0,
            }).ToList();
        }
    }

    public class SettingsRequest
    {
        // Whole rupees: the website's payment step doesn't handle paise.
        [Required, Range(0, 1000)] public int? PlatformFee { get; set; }
        [Required, Range(0, 5000)] public int? DeliveryFee { get; set; }
        [Required, Range(0, 50)] public double? MarginPercent { get; set; }
        /// <summary>The laundry's fee per order. Null keeps the current one.</summary>
        [Range(0, 1000)] public int? VendorFee { get; set; }
    }

    public class ClientRequest
    {
        [Required] public bool? Active { get; set; }
        [Required] public bool? Premium { get; set; }
        /// <summary>Laundries only. Null means the default margin.</summary>
        [Range(0, 50)] public double? MarginPercent { get; set; }
    }

    [ApiController, Route("api/mobile/admin"), MobileAuthorize(Roles = "Admin")]
    public class MobileAdminController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly UserManager<ApplicationUser> _users;
        private readonly MobileOptions _options;

        public MobileAdminController(ApplicationDbContext db, UserManager<ApplicationUser> users, IOptions<MobileOptions> options)
        {
            _db = db; _users = users; _options = options.Value;
        }

        [HttpGet("settings")]
        public async Task<IActionResult> Settings()
        {
            var s = await _db.CurrentSettings(_options);
            return Ok(new { s.PlatformFee, s.DeliveryFee, s.MarginPercent, s.VendorFee, s.UpdatedOn });
        }

        [HttpPost("settings")]
        public async Task<IActionResult> SaveSettings(SettingsRequest input)
        {
            var s = await _db.PlatformSettings.SingleOrDefaultAsync();
            if (s == null) _db.PlatformSettings.Add(s = new PlatformSettings());
            s.PlatformFee = input.PlatformFee!.Value;
            s.DeliveryFee = input.DeliveryFee!.Value;
            s.MarginPercent = input.MarginPercent!.Value;
            if (input.VendorFee is int vendorFee) s.VendorFee = vendorFee;
            s.UpdatedOn = DateTime.Now;
            s.UpdatedBy = User.FindFirstValue(ClaimTypes.NameIdentifier);
            await _db.SaveChangesAsync();
            return await Settings();
        }

        [HttpGet("clients")]
        public async Task<IActionResult> Clients(string type = "customer", string? search = null)
        {
            var laundry = type == "laundry";
            var query = ClientList.Query(_db, laundry);
            search = search?.Trim();
            if (!string.IsNullOrEmpty(search))
                query = query.Where(u => (u.FirstName + " " + u.LastName).Contains(search) || u.Email.Contains(search) || u.PhoneNumber.Contains(search));
            // Laundries waiting for approval come first.
            query = laundry ? query.OrderBy(u => u.IsActive).ThenBy(u => u.FirstName).ThenBy(u => u.Id) : query.OrderBy(u => u.FirstName).ThenBy(u => u.Id);
            return Ok(await ClientList.Describe(_db, await query.Take(200).ToListAsync(), laundry));
        }

        [HttpPost("clients/{id}")]
        public async Task<IActionResult> SaveClient(string id, ClientRequest input)
        {
            var user = await _users.FindByIdAsync(id);
            if (user == null) return NotFound(new { message = "Client not found." });
            var roles = await _users.GetRolesAsync(user);
            if (roles.Contains("Admin")) return BadRequest(new { message = "Admin accounts can't be changed here." });
            var laundry = roles.Any(r => ClientList.LaundryRoles.Contains(r));

            user.IsPremium = input.Premium!.Value;
            var block = false;
            if (laundry)
            {
                user.IsActive = input.Active!.Value;
                user.MarginPercent = input.MarginPercent;
            }
            else if (input.Active!.Value == ClientAccess.IsBlocked(user))
            {
                block = !input.Active.Value;
                user.LockoutEnabled = true;
                user.LockoutEnd = block ? DateTimeOffset.MaxValue : null;
            }
            var result = await _users.UpdateAsync(user);
            if (!result.Succeeded) return Conflict(new { message = "This client was changed by someone else. Refresh and try again." });
            if (block)
            {
                // Sign the customer out everywhere: the app at once, the website within its next security check.
                await _users.UpdateSecurityStampAsync(user);
                await _db.ApiTokens.Where(t => t.UserId == id).ExecuteDeleteAsync();
            }
            return NoContent();
        }

        /// <summary>A fresh link, for a customer who lost the one in the invoice or let it expire.</summary>
        [HttpPost("clients/{id}/invite")]
        public async Task<IActionResult> Invite(string id)
        {
            var client = await ClientList.Query(_db, laundry: false).SingleOrDefaultAsync(u => u.Id == id);
            if (client == null || ClientAccess.IsBlocked(client)) return NotFound(new { message = "This client was not found or is blocked." });
            var link = await _users.InviteLink(client, Request);
            if (link == null) return Conflict(new { message = "This client already has a way to sign in." });
            return Ok(new { message = $"Hello {client.FirstName}, your eLaundrySewa username is {client.UserName}.\nCreate your password (link works once, for 7 days):\n{link}" });
        }

        [HttpGet("report")]
        public async Task<IActionResult> Report(DateTime from, DateTime to) =>
            Reports.Invalid(from, to) is string message
                ? BadRequest(new { message })
                : Ok(await Reports.Build(_db, from, to, ReportFor.Admin, null));
    }

    /// <summary>Premium clients see reports about their own orders only.</summary>
    [ApiController, Route("api/mobile/report"), MobileAuthorize]
    public class MobileReportController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobileReportController(ApplicationDbContext db) { _db = db; }

        [HttpGet]
        public async Task<IActionResult> Mine(DateTime from, DateTime to)
        {
            var id = User.FindFirstValue(ClaimTypes.NameIdentifier);
            if (!await _db.Users.AnyAsync(u => u.Id == id && u.IsPremium))
                return StatusCode(403, new { message = "Reports are for Premium clients. Contact eLaundrySewa to upgrade." });
            if (Reports.Invalid(from, to) is string message) return BadRequest(new { message });
            var laundry = User.IsInRole("Provider") || User.IsInRole("Rider");
            return Ok(await Reports.Build(_db, from, to, laundry ? ReportFor.Laundry : ReportFor.Customer, id));
        }
    }
}
