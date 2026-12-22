using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using static ELaundry.Web.Data.Enums;

namespace ELaundry.Web.Mobile
{
    /// <summary>
    /// Reporting a problem with an order: the customer reports it with photos, the laundry that had the order and the admins
    /// reply and close it. Money is never moved here: any refund is agreed by people and written in the resolution.
    /// </summary>
    public static class Problems
    {
        public const int MostPhotos = 4, MostPerOrder = 5, MostPhotoBytes = 2_000_000;
        /// <summary>How long after delivery a problem can still be reported.</summary>
        public static readonly TimeSpan ReportWindow = TimeSpan.FromDays(14);

        public static string Name(ProblemType t) => t switch
        {
            ProblemType.Damaged => "Damaged",
            ProblemType.Missing => "Missing item",
            ProblemType.NotClean => "Not cleaned properly",
            ProblemType.Late => "Late",
            ProblemType.WrongCharge => "Wrong charge",
            _ => "Something else",
        };

        public static bool IsClosed(ProblemStatus s) => s is ProblemStatus.Resolved or ProblemStatus.Rejected;

        /// <summary>Why this order can't take a new report, or null when it can.</summary>
        public static async Task<string?> CanReport(ApplicationDbContext db, Guid orderId, OrderStatus status, string? laundryId)
        {
            if (status == OrderStatus.Cancelled) return "This order was cancelled, so there's nothing to report.";
            if (laundryId == null) return "No laundry has taken this order yet. You can cancel it instead.";
            if (status == OrderStatus.Completed)
            {
                var done = await db.OrderEvents.Where(e => e.OrderId == orderId && e.Status == OrderStatus.Completed).MaxAsync(e => (DateTime?)e.At);
                if (done != null && DateTime.Now - done > ReportWindow) return $"Problems can be reported up to {ReportWindow.Days} days after delivery.";
            }
            var reports = await db.ProblemReports.Where(r => r.OrderId == orderId).Select(r => r.Status).ToListAsync();
            if (reports.Any(s => !IsClosed(s))) return "You already have an open report on this order. Add to it instead.";
            if (reports.Count >= MostPerOrder) return "This order has too many reports. Contact eLaundrySewa.";
            return null;
        }

        public static IQueryable<ProblemReport> WithAll(ApplicationDbContext db) =>
            db.ProblemReports.AsNoTracking().Include(r => r.Messages.OrderBy(m => m.At));

        /// <summary>What every side sees. Staff also see who the customer is.</summary>
        public static async Task<object> View(ApplicationDbContext db, ProblemReport r, bool staff)
        {
            var photos = await db.ProblemPhotos.Where(p => p.ReportId == r.Id).OrderBy(p => p.At).Select(p => p.Id).ToListAsync();
            var names = await db.Users.Where(u => u.Id == r.CustomerId || u.Id == r.LaundryId).Select(u => new { u.Id, u.FirstName, u.LastName, u.PhoneNumber }).ToListAsync();
            var order = await db.Orders.Where(o => o.Id == r.OrderId).Select(o => new { o.ShopName, o.Amount }).SingleAsync();
            var customer = names.FirstOrDefault(n => n.Id == r.CustomerId);
            return new
            {
                r.Id, r.OrderId, order = OrderView.Number(r.OrderId), shop = order.ShopName, amount = order.Amount,
                type = r.Type.ToString(), typeName = Name(r.Type), status = r.Status.ToString(),
                r.Note, items = r.Items?.Split('\n') ?? Array.Empty<string>(), r.Resolution,
                createdAt = r.CreatedUtc, updatedAt = r.UpdatedUtc,
                photos,
                messages = r.Messages.Select(m => new { m.Role, m.Text, at = m.At }),
                customer = staff && customer != null ? new { name = $"{customer.FirstName} {customer.LastName}".Trim(), phone = customer.PhoneNumber } : null,
            };
        }

        public static string Short(string text) => text.Length <= 90 ? text : text[..87].TrimEnd() + "…";

        /// <summary>A new report: the laundry and the admins hear about it.</summary>
        public static async Task Reported(ApplicationDbContext db, Notifier notifier, ProblemReport r)
        {
            var title = $"Problem reported on {OrderView.Number(r.OrderId)} ⚠️";
            var body = $"{Name(r.Type)}: {Short(r.Note)}";
            if (r.LaundryId != null) await notifier.Add(db, r.LaundryId, "alert", title, body, PushChannel.Alerts, orderId: r.OrderId, action: "problems");
            foreach (var admin in await Admins(db).Where(a => a != r.LaundryId).ToListAsync())
                await notifier.Add(db, admin, "alert", title, body, PushChannel.Alerts, orderId: r.OrderId, action: "problems");
        }

        public static IQueryable<string> Admins(ApplicationDbContext db) =>
            from ur in db.UserRoles join role in db.Roles on ur.RoleId equals role.Id where role.Name == "Admin" select ur.UserId;

        /// <summary>The customer hears when their report moves on.</summary>
        public static Task StatusChanged(ApplicationDbContext db, Notifier notifier, ProblemReport r)
        {
            var n = OrderView.Number(r.OrderId);
            var (title, body) = r.Status switch
            {
                ProblemStatus.InReview => ($"We're looking into your report 🔍", $"The {Name(r.Type).ToLowerInvariant()} problem on {n} is being checked."),
                ProblemStatus.Resolved => ($"Your report on {n} is resolved ✅", Short(r.Resolution ?? "Tap to see what was decided.")),
                ProblemStatus.Rejected => ($"Update on your report for {n}", Short(r.Resolution ?? "Tap to see why.")),
                _ => ($"Your report on {n} is open again", "We'll take another look."),
            };
            return notifier.Add(db, r.CustomerId, "order", title, body, PushChannel.OrderUpdates, orderId: r.OrderId, action: "order");
        }

        /// <summary>A reply goes to the other side: staff replies to the customer, the customer's to the laundry.</summary>
        public static Task Replied(ApplicationDbContext db, Notifier notifier, ProblemReport r, ProblemMessage m)
        {
            var n = OrderView.Number(r.OrderId);
            return m.Role == "customer"
                ? r.LaundryId == null ? Task.CompletedTask
                    : notifier.Add(db, r.LaundryId, "alert", $"New reply on the {n} report 💬", Short(m.Text), PushChannel.Alerts, orderId: r.OrderId, action: "problems")
                : notifier.Add(db, r.CustomerId, "order", $"Reply about your report on {n} 💬", Short(m.Text), PushChannel.OrderUpdates, orderId: r.OrderId, action: "order");
        }

        /// <summary>Changes the status; a resolution is needed to close it. The screen says which status it saw, so a stale one is refused.</summary>
        public static async Task<IActionResult?> Move(ApplicationDbContext db, Notifier notifier, ProblemReport r, StatusRequest input, string userId, ControllerBase c)
        {
            if (!Enum.TryParse<ProblemStatus>(input.From, out var from) || !Enum.TryParse<ProblemStatus>(input.To, out var to)
                || !Enum.IsDefined(from) || !Enum.IsDefined(to) || int.TryParse(input.To, out _))
                return c.BadRequest(new { message = "Choose Open, In review, Resolved or Rejected." });
            if (from != r.Status) return c.Conflict(new { message = "Someone else changed this report. Pull down to refresh." });
            if (to == r.Status) return c.BadRequest(new { message = "The report already has this status." });
            var resolution = input.Resolution?.Trim();
            if (IsClosed(to) && string.IsNullOrEmpty(resolution))
                return c.BadRequest(new { message = "Write what was decided for the customer, including any refund agreed." });
            r.Status = to;
            if (!string.IsNullOrEmpty(resolution)) r.Resolution = resolution;
            r.UpdatedUtc = DateTime.UtcNow;
            r.UpdatedById = userId;
            await db.SaveChangesAsync();
            await StatusChanged(db, notifier, r);
            return null;
        }

        public static async Task<IActionResult> Reply(ApplicationDbContext db, Notifier notifier, Guid reportId, string text, string role, string userId, ControllerBase c)
        {
            var r = await db.ProblemReports.SingleAsync(r => r.Id == reportId);
            var m = new ProblemMessage { Id = Guid.NewGuid(), ReportId = r.Id, ByUserId = userId, Role = role, Text = text.Trim(), At = DateTime.UtcNow };
            db.ProblemMessages.Add(m);
            r.UpdatedUtc = m.At;
            await db.SaveChangesAsync();
            await Replied(db, notifier, r, m);
            return c.Ok(await View(db, await WithAll(db).SingleAsync(x => x.Id == reportId), role != "customer"));
        }

        /// <summary>The list for the laundry or the admins: open ones first, newest activity first.</summary>
        public static async Task<List<object>> List(ApplicationDbContext db, IQueryable<ProblemReport> reports, string? show)
        {
            reports = show == "closed"
                ? reports.Where(r => r.Status == ProblemStatus.Resolved || r.Status == ProblemStatus.Rejected)
                : reports.Where(r => r.Status == ProblemStatus.Open || r.Status == ProblemStatus.InReview);
            var list = await reports.Include(r => r.Messages.OrderBy(m => m.At)).OrderBy(r => r.Status).ThenByDescending(r => r.UpdatedUtc).Take(100).ToListAsync();
            var views = new List<object>();
            foreach (var r in list) views.Add(await View(db, r, true));
            return views;
        }
    }

    public class ReportProblemRequest
    {
        /// <summary>Damaged, Missing, NotClean, Late, WrongCharge or Other.</summary>
        [Required(ErrorMessage = "Choose what went wrong.")] public string Type { get; set; } = "";
        [Required(ErrorMessage = "Tell us what happened."), StringLength(1000, MinimumLength = 5, ErrorMessage = "Tell us what happened, in 5 to 1000 characters.")]
        public string Note { get; set; } = "";
        [MaxLength(30)] public List<string>? Items { get; set; }
    }

    public class ProblemReplyRequest
    {
        [Required(ErrorMessage = "Write a reply."), StringLength(1000, MinimumLength = 1)] public string Text { get; set; } = "";
    }

    public class StatusRequest
    {
        /// <summary>The status the screen showed, so a stale screen can't overwrite someone else's change.</summary>
        [Required] public string From { get; set; } = "";
        /// <summary>Open, InReview, Resolved or Rejected.</summary>
        [Required(ErrorMessage = "Choose a status.")] public string To { get; set; } = "";
        [StringLength(1000)] public string? Resolution { get; set; }
    }

    /// <summary>The customer's side: report, add photos, reply and read.</summary>
    [ApiController, Route("api/mobile"), MobileAuthorize]
    public class MobileProblemController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly Notifier _notifier;
        public MobileProblemController(ApplicationDbContext db, Notifier notifier) { _db = db; _notifier = notifier; }
        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        private IActionResult NoOrder() => NotFound(new { message = "Order not found." });

        [HttpGet("orders/{id:guid}/problems")]
        public async Task<IActionResult> ForOrder(Guid id)
        {
            var order = await _db.Orders.AsNoTracking().Where(o => o.Id == id && o.User.Id == UserId).Select(o => new { o.OrderStatus, o.ServicerId }).SingleOrDefaultAsync();
            if (order == null) return NoOrder();
            var reports = await Problems.WithAll(_db).Where(r => r.OrderId == id).OrderByDescending(r => r.CreatedUtc).ToListAsync();
            var views = new List<object>();
            foreach (var r in reports) views.Add(await Problems.View(_db, r, false));
            var why = await Problems.CanReport(_db, id, order.OrderStatus, order.ServicerId);
            return Ok(new { canReport = why == null, cantReport = why, reports = views });
        }

        [HttpPost("orders/{id:guid}/problems")]
        public async Task<IActionResult> Report(Guid id, ReportProblemRequest input)
        {
            var order = await _db.Orders.AsNoTracking().Where(o => o.Id == id && o.User.Id == UserId)
                .Select(o => new { o.OrderStatus, o.ServicerId, Items = o.Items.Select(i => i.ItemName).ToList() }).SingleOrDefaultAsync();
            if (order == null) return NoOrder();
            if (!Enum.TryParse<ProblemType>(input.Type, out var type) || !Enum.IsDefined(type) || int.TryParse(input.Type, out _))
                return BadRequest(new { message = "Choose what went wrong." });
            if (await Problems.CanReport(_db, id, order.OrderStatus, order.ServicerId) is string why) return Conflict(new { message = why });
            var items = (input.Items ?? new()).Select(i => i.Trim()).Where(i => i != "").Distinct().ToList();
            if (items.Any(i => !order.Items.Contains(i))) return BadRequest(new { message = "Choose items from this order." });
            var now = DateTime.UtcNow;
            var r = new ProblemReport
            {
                Id = Guid.NewGuid(), OrderId = id, CustomerId = UserId, LaundryId = order.ServicerId, Type = type,
                Note = input.Note.Trim(), Items = items.Count == 0 ? null : string.Join('\n', items),
                Status = ProblemStatus.Open, CreatedUtc = now, UpdatedUtc = now,
            };
            _db.ProblemReports.Add(r);
            await _db.SaveChangesAsync();
            await Problems.Reported(_db, _notifier, r);
            return Ok(await Problems.View(_db, r, false));
        }

        [HttpPost("problems/{id:guid}/photos"), RequestSizeLimit(2_500_000)]
        public async Task<IActionResult> AddPhoto(Guid id, IFormFile photo)
        {
            var r = await _db.ProblemReports.SingleOrDefaultAsync(r => r.Id == id && r.CustomerId == UserId);
            if (r == null) return NotFound(new { message = "Report not found." });
            if (Problems.IsClosed(r.Status)) return Conflict(new { message = "This report is closed." });
            if (await _db.ProblemPhotos.CountAsync(p => p.ReportId == id) >= Problems.MostPhotos)
                return BadRequest(new { message = $"You can add up to {Problems.MostPhotos} photos." });
            using var ms = new MemoryStream();
            await photo.CopyToAsync(ms);
            var bytes = ms.ToArray();
            var type = Photo.TypeOf(bytes);
            if (type == null || bytes.Length > Problems.MostPhotoBytes) return BadRequest(new { message = "Send a JPEG, PNG or WebP photo under 2 MB." });
            _db.ProblemPhotos.Add(new ProblemPhoto { Id = Guid.NewGuid(), ReportId = id, Data = bytes, ContentType = type, At = DateTime.UtcNow });
            r.UpdatedUtc = DateTime.UtcNow;
            await _db.SaveChangesAsync();
            return Ok(await Problems.View(_db, await Problems.WithAll(_db).SingleAsync(x => x.Id == id), false));
        }

        [HttpPost("problems/{id:guid}/messages")]
        public async Task<IActionResult> Reply(Guid id, ProblemReplyRequest input)
        {
            if (!await _db.ProblemReports.AnyAsync(r => r.Id == id && r.CustomerId == UserId)) return NotFound(new { message = "Report not found." });
            return await Problems.Reply(_db, _notifier, id, input.Text, "customer", UserId, this);
        }

        /// <summary>A report photo, for the customer who sent it, the laundry that had the order, and admins.</summary>
        [HttpGet("problems/{id:guid}/photos/{photoId:guid}")]
        public async Task<IActionResult> GetPhoto(Guid id, Guid photoId)
        {
            var r = await _db.ProblemReports.AsNoTracking().Where(r => r.Id == id).Select(r => new { r.CustomerId, r.LaundryId }).SingleOrDefaultAsync();
            if (r == null || (r.CustomerId != UserId && r.LaundryId != UserId && !User.IsInRole("Admin"))) return NotFound();
            var p = await _db.ProblemPhotos.AsNoTracking().SingleOrDefaultAsync(p => p.Id == photoId && p.ReportId == id);
            if (p == null) return NotFound();
            Response.Headers.CacheControl = "private, max-age=86400";
            return File(p.Data, p.ContentType);
        }
    }

    /// <summary>The laundry's side: reports on orders it had.</summary>
    [Route("api/mobile/shop/problems")]
    public class MobileShopProblemController : LaundryController
    {
        private readonly Notifier _notifier;
        public MobileShopProblemController(ApplicationDbContext db, IOptions<MobileOptions> options, Notifier notifier) : base(db, options) { _notifier = notifier; }

        [HttpGet]
        public async Task<IActionResult> List(string? show) => Ok(await Problems.List(Db, Db.ProblemReports.AsNoTracking().Where(r => r.LaundryId == UserId), show));

        [HttpPost("{id:guid}/status")]
        public async Task<IActionResult> Status(Guid id, StatusRequest input)
        {
            var r = await Db.ProblemReports.SingleOrDefaultAsync(r => r.Id == id && r.LaundryId == UserId);
            if (r == null) return NotFound(new { message = "Report not found." });
            if (await Problems.Move(Db, _notifier, r, input, UserId, this) is IActionResult refused) return refused;
            return Ok(await Problems.View(Db, await Problems.WithAll(Db).SingleAsync(x => x.Id == id), true));
        }

        [HttpPost("{id:guid}/messages")]
        public async Task<IActionResult> Reply(Guid id, ProblemReplyRequest input)
        {
            if (!await Db.ProblemReports.AnyAsync(r => r.Id == id && r.LaundryId == UserId)) return NotFound(new { message = "Report not found." });
            return await Problems.Reply(Db, _notifier, id, input.Text, "laundry", UserId, this);
        }
    }

    /// <summary>The admins' side: every report.</summary>
    [ApiController, Route("api/mobile/admin/problems"), MobileAuthorize(Roles = "Admin")]
    public class MobileAdminProblemController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly Notifier _notifier;
        public MobileAdminProblemController(ApplicationDbContext db, Notifier notifier) { _db = db; _notifier = notifier; }
        private string UserId => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        [HttpGet]
        public async Task<IActionResult> List(string? show) => Ok(await Problems.List(_db, _db.ProblemReports.AsNoTracking(), show));

        [HttpPost("{id:guid}/status")]
        public async Task<IActionResult> Status(Guid id, StatusRequest input)
        {
            var r = await _db.ProblemReports.SingleOrDefaultAsync(r => r.Id == id);
            if (r == null) return NotFound(new { message = "Report not found." });
            if (await Problems.Move(_db, _notifier, r, input, UserId, this) is IActionResult refused) return refused;
            return Ok(await Problems.View(_db, await Problems.WithAll(_db).SingleAsync(x => x.Id == id), true));
        }

        [HttpPost("{id:guid}/messages")]
        public async Task<IActionResult> Reply(Guid id, ProblemReplyRequest input)
        {
            if (!await _db.ProblemReports.AnyAsync(r => r.Id == id)) return NotFound(new { message = "Report not found." });
            return await Problems.Reply(_db, _notifier, id, input.Text, "admin", UserId, this);
        }
    }
}
