using ELaundry.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Mobile
{
    /// <summary>One laundry's price for one item.</summary>
    public record ShopPrice(string Id, string Name, string? Logo, double Price, double? Rating, int Ratings, double? Km);

    /// <summary>The same item at every open laundry that cleans it, cheapest first.</summary>
    public record PriceRow(string Name, string Category, string Service, double Low, double High, double Average, List<ShopPrice> Shops);

    /// <summary>A laundry charging well below what others charge for the same item.</summary>
    public record Deal(string Name, string Service, ShopPrice Shop, double Average, int SavePercent);

    public static class PriceListing
    {
        /// <summary>A price this far below the average of the other laundries counts as a deal.</summary>
        public const int DealPercent = 15;

        public static List<PriceRow> Rows(IEnumerable<(string ShopId, string Service, string Category, string Name, double Price)> items, IReadOnlyDictionary<string, ShopCard> shops) =>
            items.Where(i => shops.ContainsKey(i.ShopId) && i.Price > 0)
                .GroupBy(i => (Service: i.Service.Trim().ToLowerInvariant(), Name: i.Name.Trim().ToLowerInvariant()))
                .Select(g =>
                {
                    // A laundry listing the same item twice counts once, at its lower price.
                    var prices = g.GroupBy(i => i.ShopId).Select(s => s.OrderBy(i => i.Price).First())
                        .Select(i => { var s = shops[i.ShopId]; return new ShopPrice(s.Id, s.Name, s.Logo, i.Price, s.Rating, s.Ratings, s.Km); })
                        .OrderBy(p => p.Price).ThenByDescending(p => p.Rating ?? 0).ThenBy(p => p.Km ?? double.MaxValue).ToList();
                    var first = g.First();
                    return new PriceRow(first.Name.Trim(), first.Category, first.Service, prices[0].Price, prices[^1].Price, Math.Round(prices.Average(p => p.Price), 2), prices);
                })
                .OrderBy(r => r.Service).ThenBy(r => r.Category).ThenBy(r => r.Name).ToList();

        /// <summary>The cheapest laundry for each item, when it is at least <see cref="DealPercent"/>% below the others' average.</summary>
        public static List<Deal> Deals(IEnumerable<PriceRow> rows, int take = 20) =>
            rows.Where(r => r.Shops.Count >= 2)
                .Select(r =>
                {
                    var best = r.Shops[0];
                    var others = r.Shops.Skip(1).Average(p => p.Price);
                    var save = (int)Math.Floor((others - best.Price) / others * 100);
                    return new Deal(r.Name, r.Service, best, Math.Round(others, 2), save);
                })
                .Where(d => d.SavePercent >= DealPercent)
                .OrderByDescending(d => d.SavePercent).ThenByDescending(d => d.Shop.Rating ?? 0).Take(take).ToList();
    }

    [ApiController, Route("api/mobile"), MobileAuthorize]
    public class MobilePriceController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        public MobilePriceController(ApplicationDbContext db) { _db = db; }

        /// <summary>Prices across all open laundries: the price listing, each service's lowest price, and the best deals.</summary>
        [HttpGet("prices")]
        public async Task<IActionResult> Prices([Range(-90, 90)] double? lat = null, [Range(-180, 180)] double? lng = null)
        {
            var shops = (await ShopFinder.Find(_db, null, null, null, "top", lat, lng, 500)).ToDictionary(s => s.Id);
            var ids = shops.Keys.ToList();
            var items = (await _db.ShopItems.AsNoTracking().Where(i => i.IsActive && ids.Contains(i.LaundryId))
                .Select(i => new { i.LaundryId, i.Service, i.Category, i.Name, i.Price }).ToListAsync())
                .Select(i => (i.LaundryId, i.Service, i.Category, i.Name, i.Price));
            var rows = PriceListing.Rows(items, shops);
            var services = rows.GroupBy(r => r.Service).Select(g => new { name = g.Key, from = g.Min(r => r.Low), items = g.Count() })
                .OrderBy(s => s.name == Shops.CleanService ? 0 : 1).ThenBy(s => s.name);
            return Ok(new { services, deals = PriceListing.Deals(rows), items = rows });
        }
    }
}
