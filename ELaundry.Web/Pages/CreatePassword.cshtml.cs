using ELaundry.Web.Data;
using ELaundry.Web.Mobile;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Pages
{
    /// <summary>Opened from the link in an invoice, by a client whose account was made for them.</summary>
    public class CreatePasswordModel : PageModel
    {
        private readonly UserManager<ApplicationUser> _users;
        public CreatePasswordModel(UserManager<ApplicationUser> users) { _users = users; }

        [BindProperty(SupportsGet = true)] public string? UserId { get; set; }
        [BindProperty(SupportsGet = true)] public string? Code { get; set; }
        [BindProperty, Required, DataType(DataType.Password)] public string Password { get; set; } = "";
        [BindProperty, DataType(DataType.Password), Display(Name = "Confirm password"), Compare(nameof(Password), ErrorMessage = "The passwords don't match.")]
        public string ConfirmPassword { get; set; } = "";

        public string? Username { get; set; }
        public bool Done { get; set; }

        public async Task OnGetAsync()
        {
            ModelState.Clear();
            Response.Headers["Referrer-Policy"] = "no-referrer"; // the address holds the one-time code
            Username = (await _users.Invited(UserId, Code))?.UserName;
        }

        public async Task<IActionResult> OnPostAsync()
        {
            Response.Headers["Referrer-Policy"] = "no-referrer";
            var user = await _users.Invited(UserId, Code);
            Username = user?.UserName;
            if (user == null || !ModelState.IsValid) return Page();

            user.EmailConfirmed = true; // sign-in requires it, and this account was made by an admin
            var result = await _users.AddPasswordAsync(user, Password); // also makes the link unusable
            foreach (var e in result.Errors) ModelState.AddModelError(nameof(Password), e.Description);
            Done = result.Succeeded;
            return Page();
        }
    }
}
