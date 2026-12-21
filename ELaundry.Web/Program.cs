using ELaundry.Web.Core;
using ELaundry.Web.Data;
using ELaundry.Web.Hubs;
using ELaundry.Web.Mobile;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Identity.UI.Services;
using Microsoft.EntityFrameworkCore;
using System.Text.Json.Serialization;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.
var connectionString = builder.Configuration.GetConnectionString("DefaultConnection");
builder.Services.AddDbContext<ApplicationDbContext>(options =>
{
    options.UseSqlServer(connectionString);
});
builder.Services.AddDatabaseDeveloperPageExceptionFilter();
builder.Services.AddSignalR();
builder.Services.AddDefaultIdentity<ApplicationUser>(
    options =>
    {
        options.SignIn.RequireConfirmedAccount = true;

    })
    .AddRoles<IdentityRole>()
    .AddEntityFrameworkStores<ApplicationDbContext>()
    .AddTokenProvider<InviteTokenProvider>(InviteTokenProvider.ProviderName);

builder.Services.Configure<EmailSettings>(builder.Configuration.GetSection("EmailSettings"));
builder.Services.AddTransient<IEmailSender, EmailSender>();

Task HandleOnRemoteFailure(RemoteFailureContext context)
{
    context.HandleResponse();
    context.Response.Redirect("/Account/Login?error=" + context.Failure.Message);
    return Task.CompletedTask;
}

builder.Services.AddControllers()
    .AddJsonOptions(options =>
    {
        options.JsonSerializerOptions.ReferenceHandler = ReferenceHandler.IgnoreCycles;

    });
var authentication = builder.Services.AddAuthentication();
var google = builder.Configuration.GetSection("Authentication:Google");
// Without the keys the site still runs, only without the Google button.
if (!string.IsNullOrEmpty(google["ClientId"]) && !string.IsNullOrEmpty(google["ClientSecret"]))
{
    authentication.AddGoogle(options =>
    {
        options.ClientId = google["ClientId"]!;
        options.ClientSecret = google["ClientSecret"]!;
    });
}

builder.Services.ConfigureApplicationCookie(o =>
{
    o.ExpireTimeSpan = TimeSpan.FromDays(5);
    o.SlidingExpiration = true;
});

builder.Services.Configure<DataProtectionTokenProviderOptions>(o =>
       o.TokenLifespan = TimeSpan.FromHours(3));

builder.Services.AddScoped<ISeed, Seed>();
builder.Services.AddHttpClient<WebsitePayments>(c => c.Timeout = TimeSpan.FromSeconds(15));
builder.Services.AddMobileApi(builder.Configuration);

var app = builder.Build();
RazorpayKeys.LogState(app.Configuration, app.Environment, app.Logger);

// Configure the HTTP request pipeline.
if (app.Environment.IsDevelopment())
{
    app.UseMigrationsEndPoint();
}
else
{
    app.UseExceptionHandler("/Error");
    // The default HSTS value is 30 days. You may want to change this for production scenarios, see https://aka.ms/aspnetcore-hsts.
    app.UseHsts();
}

// The emulator reaches the local API over plain http; everywhere else https is required.
app.UseWhen(
    c => !(app.Environment.IsDevelopment() && c.Request.Path.StartsWithSegments("/api")),
    b => b.UseHttpsRedirection());
app.UseStaticFiles();
app.UseRouting();


app.UseAuthentication();
app.UseAuthorization();

//app.MapRazorPages();
app.UseEndpoints(endpoints =>
{
    endpoints.MapRazorPages();
    endpoints.MapControllers(); // Add this line to map API controllers
});
app.MapHub<NotificationHub>("/notificationHub");
await app.SeedTestAccounts();
app.Run();
