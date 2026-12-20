using ELaundry.Web.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace ELaundry.Web.Areas.Identity.Pages.Account.Manage
{
    [Authorize]
    public class OrdersListModel : PageModel
    {
        private readonly ELaundry.Web.Data.ApplicationDbContext _context;
        private readonly UserManager<ApplicationUser> _userManager;
        public List<PriceMaster> SelectedItemPriceValues { get; set; } = new List<PriceMaster>();
        public OrdersListModel(ELaundry.Web.Data.ApplicationDbContext context,
            UserManager<ApplicationUser> userManager)
        {
            _userManager = userManager;
            _context = context;
        }

        public List<Orders> Orders { get; set; } = new List<Orders>();
        public string OrderId { get; set; } = "";
        public async Task OnGetAsync(string orderId = "")
        {

            if (User.Identity.IsAuthenticated)
            {
                var user = await _userManager.FindByNameAsync(User.Identity.Name);

                if (orderId != "")
                {
                    OrderId = orderId;
                    Orders = await _context.Orders.Include(a => a.User)
                    .Include(a => a.Items)
                    .Include(a => a.Address)
                    .Include(a => a.OrderDetail)
                    .Where(a => a.User.UserName == user.UserName && a.Id.ToString() == orderId).ToListAsync();
                }
                else
                {
                    Orders = await _context.Orders.Include(a => a.User)
                    .Include(a => a.Items)
                    .Include(a => a.Address)
                    .Include(a => a.OrderDetail)
                    .Where(a => a.User.UserName == user.UserName)
                    .OrderByDescending(a => a.OrderedOn).ToListAsync();
                }

            }
            else
            {
                if (orderId != "")
                    RedirectToPage("./Account/Login", new { ReturnUrl = $"/Identity/Account/Manage/OrdersList?orderId={orderId}" });
            }
        }
    }
}
