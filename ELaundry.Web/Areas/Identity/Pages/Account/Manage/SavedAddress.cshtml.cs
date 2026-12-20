using ELaundry.Web.Data;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace ELaundry.Web.Areas.Identity.Pages.Account.Manage
{
    public class SavedAddressModel : PageModel
    {
        private ApplicationDbContext _context;
        private readonly UserManager<ApplicationUser> _userManager;

        public SavedAddressModel(ApplicationDbContext context, UserManager<ApplicationUser> userManager)
        {
            _context = context;
            _userManager = userManager;
        }
        [TempData]
        public string StatusMessage { get; set; }
        public List<Address> Addresses { get; set; } = new List<Address>();
        public async Task OnGet()
        {
            var _user = await _userManager.FindByNameAsync(User.Identity.Name);
            if (_user == null)
            {
                RedirectToPage("./Account/Login", new { ReturnUrl = $"~/Identity/Account/Manage/SavedAddress" });
            }
            var addresses = await _context.Address.Include(a => a.User).Where(a => a.User.Id == _user.Id && !a.IsArchived).ToListAsync();

            if (addresses != null && addresses.Count > 0)
            {
                this.Addresses = addresses;
            }

        }

        public async Task<IActionResult> OnPostDelete([FromBody] AddressInput addressInputs)
        {
            var userId = _userManager.GetUserId(User);
            var _address = addressInputs == null ? null : await _context.Address.Where(a => a.Id == addressInputs.Id && a.User.Id == userId).SingleOrDefaultAsync();
            if (_address != null)
            {
                var _orderExists = await _context.Orders.Include(a => a.Address).AnyAsync(a => a.Address.Id == addressInputs.Id);

                if (_orderExists)
                {
                    StatusMessage = "Selected address can not be deleted as it is associated with your Orders.";
                }
                else
                {
                    _context.Address.Remove(_address);
                    await _context.SaveChangesAsync();
                    StatusMessage = "Selected address has been deleted.";
                }
                return new JsonResult(new { id = _address.Id });
            }
            return BadRequest("No data found");
        }

        public async Task<IActionResult> OnPostEdit([FromBody] AddressInput addressInputs)
        {
            if (addressInputs == null || !addressInputs.IsComplete) return BadRequest("Please fill in the whole address.");
            var user = await _userManager.GetUserAsync(User);
            Address address;
            if (addressInputs.Id is Guid id)
            {
                address = await _context.Address.SingleOrDefaultAsync(a => a.Id == id && a.User.Id == user.Id);
                if (address == null) return NotFound();
            }
            else
            {
                address = new Address { User = user };
                _context.Address.Add(address);
            }
            addressInputs.CopyTo(address);
            await _context.SaveChangesAsync();
            StatusMessage = "Your address has been saved";
            return new JsonResult(new { id = address.Id });
        }
    }
}
