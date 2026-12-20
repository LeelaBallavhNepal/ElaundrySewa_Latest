using ELaundry.Web.Hubs;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.AspNetCore.SignalR;

namespace ELaundry.Web.Areas.Riders.Pages
{
    public class IndexModel : PageModel
    {
        private readonly IHubContext<NotificationHub> _hubContext;

        public IndexModel(IHubContext<NotificationHub> hubContext)
        {
            _hubContext = hubContext;
        }

        public async Task OnGet()
        {
            //await _hubContext.Groups.AddToGroupAsync(HttpConte, "Riders");

        }

        public IActionResult OnPostAssociateConnectionId(string connectionId = "")
        {
            // Associate the connection ID with the user account (you may store this in a database)
            // Example: Save connectionId with the current user or rider entity

            return new EmptyResult();
        }

        public async Task OnReceiveNotification(string message)
        {
            // Handle the received notification (e.g., show a notification on the rider dashboard)
            // ...
        }
    }
}
