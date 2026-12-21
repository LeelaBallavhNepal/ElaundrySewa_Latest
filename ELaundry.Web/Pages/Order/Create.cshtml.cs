using ELaundry.Web.Core;
using ELaundry.Web.Data;
using ELaundry.Web.Mobile;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.Text.Json;

namespace ELaundry.Web.Pages.Order
{
    [Authorize]
    public class CreateModel : PageModel
    {
        private readonly ApplicationDbContext _context;
        private readonly UserManager<ApplicationUser> _userManager;
        private readonly WebsitePayments _payments;
        private readonly MobileOptions _feeDefaults;
        // The page's script reads these names as they are written here.
        private static readonly JsonSerializerOptions AsWritten = new();

        public CreateModel(ApplicationDbContext context, UserManager<ApplicationUser> userManager, WebsitePayments payments, IOptions<MobileOptions> feeDefaults)
        {
            _context = context;
            _userManager = userManager;
            _payments = payments;
            _feeDefaults = feeDefaults.Value;
        }

        public IList<ItemCategory> Categories { get; set; }
        public IList<Address> Addresses { get; set; }
        public PlatformSettings Fees { get; set; }
        public string StatusMessage { get; set; }
        public ApplicationUser CurrentUser { get; set; }

        private string UserId => _userManager.GetUserId(User);
        private string SiteUrl => $"{Request.Scheme}://{Request.Host}";

        public async Task<IActionResult> OnGet()
        {
            CurrentUser = await _userManager.GetUserAsync(User);
            if (CurrentUser == null) return Challenge();
            Fees = await _context.CurrentSettings(_feeDefaults);
            Categories = await _context.Categories.Include(a => a.PriceMasters).ToListAsync();
            Addresses = await _context.Address.Where(x => x.User.Id == UserId && !x.IsArchived).ToListAsync();
            StatusMessage = TempData["PhUpdate"]?.ToString();
            return Page();
        }

        public async Task<IActionResult> OnPostUpdatePhoneNumber()
        {
            var user = await _userManager.GetUserAsync(User);
            if (user == null) return Challenge();
            user.PhoneNumber = Request.Form["PhoneNumber"].ToString();
            await _context.SaveChangesAsync();
            TempData["PhUpdate"] = "Phone Number added to your Profile.";
            return await OnGet();
        }

        /// <summary>Creates an order, or replaces the clothes on one that is not paid yet.</summary>
        public async Task<IActionResult> OnPostNewOrder([FromBody] List<OrderInputs> lines)
        {
            if (lines == null || lines.Count == 0 || lines.Any(l => l == null || l.ItemCount < 1 || l.ItemCount > 100)
                || lines.Select(l => l.OrderId).Distinct().Count() > 1)
                return Problem(400, "Please check your items and try again.");

            var ids = lines.Select(l => l.PriceId).Distinct().ToList();
            var prices = await _context.PriceMaster.AsNoTracking().Where(p => ids.Contains(p.Id)).ToDictionaryAsync(p => p.Id);
            if (ids.Count != lines.Count || prices.Count != ids.Count)
                return Problem(400, "The price list has changed. Please clear your items and choose them again.");

            var orderId = lines[0].OrderId;
            if (orderId is Guid existing)
            {
                if (!await IsMine(existing)) return NotYours();
                // It may have been paid in another window.
                var paid = await _payments.Confirm(existing, SiteUrl);
                if (paid != PaymentResult.NotPaid) return PaidOrUnknown(paid);
            }

            var fees = await _context.CurrentSettings(_feeDefaults);
            await using var tx = await _context.Database.BeginTransactionAsync();
            Orders order;
            if (orderId is Guid id)
            {
                order = await LockOpenOrder(id);
                if (order == null) return PaidOrUnknown(PaymentResult.Paid);
                _context.Items.RemoveRange(order.Items);
            }
            else
            {
                order = new Orders { Id = Guid.NewGuid(), User = await _userManager.GetUserAsync(User) };
                _context.Orders.Add(order);
            }

            _context.Items.AddRange(lines.Select(l => new Items
            {
                Id = Guid.NewGuid(),
                ItemType = prices[l.PriceId].Key,
                ItemName = prices[l.PriceId].Value,
                ItemPrice = prices[l.PriceId].Amount,
                ItemCount = l.ItemCount,
                Orders = order
            }));
            order.PlatformFee = fees.PlatformFee;
            order.DeliveryFee = fees.DeliveryFee;
            order.Amount = Math.Round(lines.Sum(l => prices[l.PriceId].Amount * l.ItemCount) + fees.PlatformFee + fees.DeliveryFee, 2);
            order.OrderedOn = order.LastUpdatedOn = DateTime.Now;
            order.OrderStatus = Enums.OrderStatus.PendingAddress;
            await _context.SaveChangesAsync();
            await tx.CommitAsync();
            return new JsonResult(new { orderId = order.Id });
        }

        public async Task<IActionResult> OnPostAddAddress([FromBody] AddressInput input)
        {
            if (input == null || !input.IsComplete) return Problem(400, "Please fill in the whole address.");
            var address = new Address { User = await _userManager.GetUserAsync(User) };
            input.CopyTo(address);
            _context.Address.Add(address);
            await _context.SaveChangesAsync();
            return new JsonResult(new { id = address.Id });
        }

        public async Task<IActionResult> OnPostUpdateOrderStatus([FromBody] OrderIdInput input)
        {
            if (input == null || !await IsMine(input.OrderId)) return NotYours();
            var address = await _context.Address.SingleOrDefaultAsync(a => a.Id == input.AddressId && a.User.Id == UserId && !a.IsArchived);
            if (address == null) return Problem(400, "Please select an address to continue.");

            await using var tx = await _context.Database.BeginTransactionAsync();
            var order = await LockOpenOrder(input.OrderId);
            if (order == null) return PaidOrUnknown(PaymentResult.Paid);
            order.Address = address;
            order.OrderStatus = Enums.OrderStatus.ConfirmOrder;
            order.LastUpdatedOn = DateTime.Now;
            await _context.SaveChangesAsync();
            await tx.CommitAsync();
            return new JsonResult(new { orderId = order.Id });
        }

        public async Task<IActionResult> OnGetGetOrderDetails([FromQuery] Guid orderId)
        {
            var order = await _context.Orders.AsNoTracking().Include(a => a.Items).SingleOrDefaultAsync(a => a.Id == orderId && a.User.Id == UserId);
            if (order == null) return NotYours();

            var keys = order.Items.Select(i => i.ItemType).ToList();
            var prices = await _context.PriceMaster.AsNoTracking().Where(p => keys.Contains(p.Key)).ToListAsync();
            return new JsonResult(new
            {
                order.Id,
                order.Amount,
                Items = order.Items.Select(i =>
                {
                    // Orders from before names were stored have only the key.
                    var price = prices.FirstOrDefault(p => p.Key == i.ItemType && (i.ItemName == null || p.Value == i.ItemName));
                    return new { PriceId = price?.Id ?? Guid.Empty, Name = i.ItemName ?? price?.Value ?? i.ItemType, i.ItemPrice, i.ItemCount };
                })
            }, AsWritten);
        }

        public async Task<IActionResult> OnPostCreatePayment([FromBody] OrderIdInput input)
        {
            if (input == null || !await IsMine(input.OrderId)) return NotYours();
            // Without keys Razorpay can't be asked at all, so say so plainly instead of "try again".
            if (!_payments.IsReady) return Problem(503, "Online payment isn't available right now. Please contact eLaundry Sewa.");
            var paid = await _payments.Confirm(input.OrderId, SiteUrl);
            if (paid != PaymentResult.NotPaid) return PaidOrUnknown(paid);

            var order = await _context.Orders.AsNoTracking().SingleAsync(o => o.Id == input.OrderId);
            if (order.OrderStatus != Enums.OrderStatus.ConfirmOrder && order.OrderStatus != Enums.OrderStatus.PaymentFailed)
                return Problem(400, "Please select an address before you pay.");
            var checkout = await _payments.Start(order);
            return checkout == null ? PaidOrUnknown(PaymentResult.Unknown) : new JsonResult(checkout);
        }

        public async Task<IActionResult> OnPostPaymentCallback([FromBody] PaymentCallbackInputModel input)
        {
            if (input == null || !await IsMine(input.OrderId)) return NotYours();
            var result = await _payments.Confirm(input.OrderId, SiteUrl);
            if (result == PaymentResult.NotPaid && !input.IsSuccess)
            {
                await _context.Orders.Where(o => o.Id == input.OrderId && o.OrderStatus == Enums.OrderStatus.ConfirmOrder)
                    .ExecuteUpdateAsync(s => s.SetProperty(o => o.OrderStatus, Enums.OrderStatus.PaymentFailed).SetProperty(o => o.LastUpdatedOn, DateTime.Now));
                var id = input.OrderId.ToString();
                var attempt = await _context.OrderDetail.Where(a => a.OrderDetailId == id && !a.IsSuccess).OrderByDescending(a => a.CreatedDate).FirstOrDefaultAsync();
                if (attempt != null)
                {
                    static string Short(string s) => s?.Length > 500 ? s[..500] : s;
                    attempt.Code = Short(input.Code);
                    attempt.PaymentFailureDescription = Short(input.PaymentFailureDescription);
                    attempt.PaymentFailureReason = Short(input.PaymentFailureReason);
                    attempt.PaymentFailureStep = Short(input.PaymentFailureStep);
                    attempt.PaymentSource = Short(input.PaymentSource);
                    await _context.SaveChangesAsync();
                }
            }
            return new JsonResult(new { paid = result == PaymentResult.Paid });
        }

        private Task<bool> IsMine(Guid orderId)
        {
            var userId = UserId;
            return _context.Orders.AnyAsync(o => o.Id == orderId && o.User.Id == userId);
        }

        /// <summary>The customer's own order if it is still unpaid, held until the transaction ends.</summary>
        private async Task<Orders> LockOpenOrder(Guid id)
        {
            var userId = UserId;
            await _context.Database.ExecuteSqlInterpolatedAsync($"SELECT 1 FROM Orders WITH (UPDLOCK, ROWLOCK) WHERE Id = {id}");
            return await _context.Orders.Include(o => o.Items)
                .SingleOrDefaultAsync(o => o.Id == id && o.User.Id == userId && WebsitePayments.Open.Contains(o.OrderStatus));
        }

        private static JsonResult Problem(int status, string message) => new(new { message }) { StatusCode = status };

        // The same answer for a missing order and someone else's, so order numbers can't be tested.
        private static JsonResult NotYours() => Problem(404, "This order was not found. Please start a new one.");

        private static JsonResult PaidOrUnknown(PaymentResult result) => result == PaymentResult.Paid
            ? Problem(409, "This order is already placed. You can see it under My Orders.")
            : Problem(503, "We can't reach the payment service right now. Please try again in a few minutes.");
    }
}
