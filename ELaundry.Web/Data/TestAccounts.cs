using Microsoft.AspNetCore.Identity;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;

namespace ELaundry.Web.Data
{
    public class TestAccount
    {
        public string FirstName { get; set; } = "";
        public string LastName { get; set; } = "";
        public string Email { get; set; } = "";
        public string Phone { get; set; } = "";
        public string Password { get; set; } = "";
        /// <summary>Empty for a customer, "Provider" for a laundry, or "Admin".</summary>
        public string Role { get; set; } = "";
    }

    /// <summary>
    /// Creates the accounts listed under "TestAccounts" in appsettings.Development.json,
    /// with their passwords in user secrets (TestAccounts:0:Password and so on).
    /// Runs only in Development against a local database. Existing accounts are left as they are.
    /// </summary>
    public static class TestAccounts
    {
        public static async Task SeedTestAccounts(this WebApplication app)
        {
            var accounts = app.Configuration.GetSection("TestAccounts").Get<List<TestAccount>>();
            if (!app.Environment.IsDevelopment() || accounts == null || accounts.Count == 0) return;

            using var scope = app.Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
            if (!IsLocal(db.Database.GetConnectionString()))
            {
                app.Logger.LogWarning("Test accounts skipped: the database is not local.");
                return;
            }
            if (!await db.Database.CanConnectAsync() || (await db.Database.GetPendingMigrationsAsync()).Any())
            {
                app.Logger.LogWarning("Test accounts skipped: create or update the database, then restart.");
                return;
            }

            await scope.ServiceProvider.GetRequiredService<ISeed>().SeedDefaults(); // roles and prices
            var users = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            foreach (var a in accounts)
            {
                if (await users.FindByEmailAsync(a.Email) is ApplicationUser existing)
                {
                    if (a.Role == "Provider") await Mobile.Shops.OwnShop(db, existing.Id, open: true);
                    continue;
                }
                if (a.Password == "")
                {
                    app.Logger.LogWarning("Test account {Email} skipped: no password in user secrets.", a.Email);
                    continue;
                }
                var user = new ApplicationUser
                {
                    FirstName = a.FirstName, LastName = a.LastName, Email = a.Email, UserName = a.Email,
                    PhoneNumber = a.Phone, EmailConfirmed = true, IsActive = true,
                };
                var result = await users.CreateAsync(user, a.Password);
                if (result.Succeeded && a.Role != "") result = await users.AddToRoleAsync(user, a.Role);
                if (result.Succeeded && a.Role == "Provider") await Mobile.Shops.OwnShop(db, user.Id, open: true);
                if (result.Succeeded) app.Logger.LogInformation("Test account created: {Email}", a.Email);
                else app.Logger.LogError("Test account {Email} failed: {Errors}", a.Email, string.Join(" ", result.Errors.Select(e => e.Description)));
            }
        }

        private static bool IsLocal(string? connection)
        {
            var server = new SqlConnectionStringBuilder(connection).DataSource.ToLowerInvariant();
            if (server.StartsWith("(localdb)")) return true;
            var host = server.Replace("tcp:", "").Split('\\', ',')[0].Trim();
            return host is "." or "(local)" or "localhost" or "127.0.0.1";
        }
    }
}
