using Microsoft.AspNetCore.Identity;

namespace ELaundry.Web.Data
{
    public class Seed : ISeed
    {
        private RoleManager<IdentityRole> _roleManager;
        private UserManager<ApplicationUser> _userManager;
        private ApplicationDbContext _db;
        IServiceProvider _serviceProvider;
        private readonly IConfiguration _configuration;
        public Seed(IServiceProvider serviceProvider, RoleManager<IdentityRole> roleManager,
            UserManager<ApplicationUser> userManager, ApplicationDbContext db, IConfiguration configuration)
        {
            _serviceProvider = serviceProvider;
            _roleManager = roleManager;
            _userManager = userManager;
            _db = db;
            _configuration = configuration;
        }

        public async Task SeedDefaults()
        {

            bool x = await _roleManager.RoleExistsAsync("Admin");
            if (!x)
            {
                // first we create Admin rool    
                var role = new IdentityRole();
                role.Name = "Admin";
                await _roleManager.CreateAsync(role);
            }

            // The first admin is created only once a password for it is configured.
            string? userPWD = _configuration["Seed:AdminPassword"];
            if (!string.IsNullOrEmpty(userPWD) && (await _userManager.GetUsersInRoleAsync("Admin")).Count == 0)
            {


                //Here we create a Admin super user who will maintain the website                   

                var user = new ApplicationUser();
                user.FirstName = "Admin";
                user.LastName = "Admin";
                user.UserName = "admin";
                user.Email = "admin@gmail.com";

                IdentityResult chkUser = await _userManager.CreateAsync(user, userPWD);

                //Add default User to Role Admin    
                if (chkUser.Succeeded)
                {
                    var result1 = await _userManager.AddToRoleAsync(user, "Admin");
                }
            }

            x = await _roleManager.RoleExistsAsync("Provider");
            if (!x)
            {
                var role = new IdentityRole();
                role.Name = "Provider";
                await _roleManager.CreateAsync(role);
            }

            x = await _roleManager.RoleExistsAsync("Rider");
            if (!x)
            {
                var role = new IdentityRole();
                role.Name = "Rider";
                await _roleManager.CreateAsync(role);
            }

            AddDefaultPrice();
        }

        private async void AddDefaultPrice()
        {
            var _masterData = _db.PriceMaster.ToList();
            //if (_masterData.Count > 0)
            //{
            //    _db.PriceMaster.RemoveRange(_masterData);
            //    _db.SaveChanges();
            //}
            if (_masterData.Count == 0)
            {
                var _men = new ItemCategory
                {
                    Id = Guid.NewGuid(),
                    Name = "Men",
                    Description = "Men's wear"
                };

                var _women = new ItemCategory
                {
                    Id = Guid.NewGuid(),
                    Name = "Women",
                    Description = "Women's wear"
                };
                var ironCategory = new ItemCategory
                {
                    Id = Guid.NewGuid(),
                    Name = "Iron / Polish",
                    Description = "Only for Iron or Polish"
                };

                _db.Categories.AddRange(_men,
                    _women,
                    ironCategory,
                     new ItemCategory
                     {
                         Id = Guid.NewGuid(),
                         Name = "Kids",
                         Description = "Kids' wear"
                     },
                     new ItemCategory
                     {
                         Id = Guid.NewGuid(),
                         Name = "Household",
                         Description = "Household Values"
                     });




                _db.PriceMaster.Add(new PriceMaster { Value = "Shirt", Amount = 45.00, Category = _men, Key = "MS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Party Wear Shirt", Amount = 50.00, Category = _men, Key = "MPWS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Jeans/ Woolen Shirt", Amount = 50.00, Category = _men, Key = "MJWS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "T Shirt", Amount = 45.00, Category = _men, Key = "MTS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "T Shirt Woolen", Amount = 50.00, Category = _men, Key = "MTWS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Normal Pant", Amount = 45.00, Category = _men, Key = "MNP" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Jeans Pant", Amount = 70.00, Category = _men, Key = "MJP" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Half Pant", Amount = 35.00, Category = _men, Key = "MHP" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Night Dress (2 Pcs.)", Amount = 120.00, Category = _men, Key = "MND" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Tie", Amount = 20.00, Category = _men, Key = "MT" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Coat / Blazer", Amount = 190.00, Category = _men, Key = "MCB" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Modi Coat", Amount = 140.0, Category = _men, Key = "MMC" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Suit 2 Pieces", Amount = 250.00, Category = _men, Key = "MS2P" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Suit 3 Pieces", Amount = 330.00, Category = _men, Key = "MS3P" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Long Coat", Amount = 250.00, Category = _men, Key = "MLC" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Jumper", Amount = 150.00, Category = _men, Key = "MJM" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Jacket - Half", Amount = 140.00, Category = _men, Key = "MJH" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Jacket - Half with Cap", Amount = 160.00, Category = _men, Key = "MJHC" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Jacket . Normal", Amount = 180.00, Category = _men, Key = "MJN" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Jacket with Cap", Amount = 220.00, Category = _men, Key = "MJC" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Jacket with Fur", Amount = 220.00, Category = _men, Key = "MJF" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Long Heavy Jacket", Amount = 250.00, Category = _men, Key = "MLHJ" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Leather Jacket", Amount = 300.0, Category = _men, Key = "MLJ" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Feather Jacket", Amount = 200.00, Category = _men, Key = "MFJ" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Track Suit - 2 Pcs.", Amount = 220.0, Category = _men, Key = "MTS2P" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Sweater - Half", Amount = 120.00, Category = _men, Key = "MSWH" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Sweater - Full", Amount = 150.00, Category = _men, Key = "MSWF" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Shawl", Amount = 120.00, Category = _men, Key = "MSWL" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Sherwani", Amount = 500.00, Category = _men, Key = "MSW" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Long Sherwani", Amount = 700.00, Category = _men, Key = "MLSW" });

                _db.PriceMaster.Add(new PriceMaster { Value = "Saree", Amount = 300, Category = _women, Key = "WMS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Tensil Work Saree - Heavy", Amount = 500, Category = _women, Key = "WMTWSH" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Banarasi Saree", Amount = 500, Category = _women, Key = "WMBS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Ghagra Choli", Amount = 500, Category = _women, Key = "WMGC" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Kurti - Top", Amount = 60.00, Category = _women, Key = "WMKT" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Kurti Normal", Amount = 120, Category = _women, Key = "WMKN" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Kurti Heavy", Amount = 400, Category = _women, Key = "WMKH" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Kurti Long", Amount = 200, Category = _women, Key = "WMKL" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Gown", Amount = 1500, Category = _women, Key = "WMG" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Wedding Gown", Amount = 2000, Category = _women, Key = "WMWG" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Leggings / Payjama", Amount = 100, Category = _women, Key = "WMLP" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Chunni", Amount = 500, Category = _women, Key = "WMC" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Blouse", Amount = 200, Category = _women, Key = "WMB" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Woolen Blouse", Amount = 200, Category = _women, Key = "WMWB" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Short Skirt", Amount = 200, Category = _women, Key = "WMSS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Nightie", Amount = 120, Category = _women, Key = "WMN" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Ladies Bakku", Amount = 350, Category = _women, Key = "WMLB" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Woolen Payjama", Amount = 80.00, Category = _women, Key = "WMWP" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Hanju", Amount = 200, Category = _women, Key = "WMH" });


                _db.PriceMaster.Add(new PriceMaster { Value = "Jeans", Amount = 12.00, Category = ironCategory, Key = "IRJ" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Suit 2 Pcs.", Amount = 60.00, Category = ironCategory, Key = "IRS2P" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Suit 3 Pcs.", Amount = 90.00, Category = ironCategory, Key = "IRSP" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Jacket", Amount = 40.00, Category = ironCategory, Key = "IRJ" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Long Coat", Amount = 70.00, Category = ironCategory, Key = "IRLC" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Leather Jacket", Amount = 250.00, Category = ironCategory, Key = "IRLJ" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Sweater", Amount = 40.00, Category = ironCategory, Key = "IRS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Sherwani", Amount = 300, Category = ironCategory, Key = "IRSW" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Shawl", Amount = 25.00, Category = ironCategory, Key = "IRS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "T - Shirt", Amount = 12.00, Category = ironCategory, Key = "IRTS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Tie", Amount = 10.00, Category = ironCategory, Key = "IRT" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Blouse", Amount = 50, Category = ironCategory, Key = "IRB" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Curtain", Amount = 120, Category = ironCategory, Key = "IRC" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Shirt", Amount = 12.00, Category = ironCategory, Key = "IRS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Pant", Amount = 12.00, Category = ironCategory, Key = "IRP" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Coat", Amount = 45.00, Category = ironCategory, Key = "IRC" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Kurti", Amount = 315.00, Category = ironCategory, Key = "IRK" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Saree", Amount = 100, Category = ironCategory, Key = "IRS" });
                _db.PriceMaster.Add(new PriceMaster { Value = "Payjama", Amount = 312.00, Category = ironCategory, Key = "IRP" });


                _db.SaveChanges();
            }
        }
    }
}
