using Microsoft.AspNetCore.SignalR;

namespace ELaundry.Web.Hubs
{
    public class NotificationHub : Hub
    {
        // Only the server sends notifications. A public send method here could be called by anyone.
        public string GetConnectionId()
        {
            return Context.ConnectionId;
        }
    }
}
