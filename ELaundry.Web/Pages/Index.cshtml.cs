using ELaundry.Web.Core;
using ELaundry.Web.Data;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace ELaundry.Web.Pages
{
    public class IndexModel : PageModel
    {
        private readonly ApplicationDbContext _context;
        private readonly UserManager<ApplicationUser> _userManager;
        private readonly WebsitePayments _payments;
        private readonly ISeed _seed;
        private readonly ILogger<IndexModel> _logger;

        public IndexModel(ApplicationDbContext context, UserManager<ApplicationUser> userManager, WebsitePayments payments, ISeed seed, ILogger<IndexModel> logger)
        {
            _context = context;
            _userManager = userManager;
            _payments = payments;
            _seed = seed;
            _logger = logger;
        }

        public List<Orders> Orders { get; set; } = new List<Orders>();
        public Orders PendingOrders { get; set; }
        /// <summary>Names for orders from before the name was stored on the item.</summary>
        public Dictionary<string, string> ItemNames { get; set; } = new();

        public async Task OnGetAsync()
        {
            try
            {
                await _seed.SeedDefaults();
                var userId = _userManager.GetUserId(User);
                if (userId == null) return;

                // Finds payments whose result never came back, for example because the browser was closed.
                var ids = await _context.OrderDetail.Where(d => d.RazorPayOrderId != null).Select(d => d.OrderDetailId)
                    .Where(d => _context.Orders.Any(o => o.Id.ToString() == d && o.User.Id == userId && WebsitePayments.Open.Contains(o.OrderStatus)))
                    .Distinct().Take(5).ToListAsync();
                foreach (var id in ids)
                    await _payments.Confirm(Guid.Parse(id), $"{Request.Scheme}://{Request.Host}");

                Orders = await _context.Orders.AsNoTracking()
                    .Include(a => a.Items)
                    .Include(a => a.Address)
                    .Include(a => a.OrderDetail)
                    .Where(a => a.User.Id == userId)
                    .OrderByDescending(a => a.OrderedOn).Take(5).ToListAsync();
                ItemNames = (await _context.PriceMaster.AsNoTracking().ToListAsync()).GroupBy(p => p.Key).ToDictionary(g => g.Key, g => g.First().Value);
                PendingOrders = Orders.FirstOrDefault(x => x.OrderStatus == Enums.OrderStatus.PendingAddress || x.OrderStatus == Enums.OrderStatus.ConfirmOrder);
            }
            catch (Exception e)
            {
                _logger.LogError(e, "Could not load the home page's orders.");
            }
        }
    }
}
