import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../activity.dart';
import '../models.dart';
import '../place.dart';
import '../prices.dart';
import '../ui.dart';
import 'stores.dart';

const navy = Color(0xFF0F1D36);
const dealGreen = Color(0xFF1B7F4B);

/// A picture for each kind of service, by the words in its name.
IconData serviceIcon(String service) {
  final s = service.toLowerCase();
  if (s.contains('iron') || s.contains('press')) return Icons.iron_rounded;
  if (s.contains('dry')) return Icons.dry_cleaning_rounded;
  if (s.contains('shoe') || s.contains('sneaker')) return Icons.snowshoeing_rounded;
  if (s.contains('curtain') || s.contains('carpet')) return Icons.curtains_rounded;
  if (s.contains('bed') || s.contains('blanket') || s.contains('quilt')) return Icons.bed_rounded;
  if (s.contains('stain') || s.contains('premium') || s.contains('care')) return Icons.auto_awesome_rounded;
  if (s.contains('wash') || s.contains('clean') || s.contains('laundry')) return Icons.local_laundry_service_rounded;
  return Icons.checkroom_rounded;
}

/// Soft background colours for the service tiles, in turn.
const tileColours = [Color(0xFFE9EFF8), Color(0xFFF6EEDC), Color(0xFFE5F2EB), Color(0xFFF4E6EE), Color(0xFFECE9F7), Color(0xFFE6F1F4)];

/// Turns a laundry from the price list into one the store page can open.
Shop shopOf(ShopPrice p) => Shop.fromJson({'id': p.id, 'name': p.name, 'logo': p.logo, 'rating': p.rating, 'ratings': p.ratings, 'km': p.km});

/// A small tag such as "Save 20%" or "From ₹30".
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.colour = dealGreen, this.radius = const BorderRadius.all(Radius.circular(8))});
  final String text;
  final Color colour;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: colour, borderRadius: radius),
    child: Text(
      text,
      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
    ),
  );
}

/// A service as a tile in the home page's grid: a soft square with its picture, the name under it, and its lowest price.
class ServiceTile extends StatelessWidget {
  const ServiceTile({super.key, required this.name, required this.from, required this.colour, required this.onTap});
  final String name;
  final double? from;
  final Color colour;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: [name, if (from != null) 'from ${rupees(from!)}'].join(', '),
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(16)),
              alignment: Alignment.center,
              child: Icon(serviceIcon(name), size: 34, color: navy),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 12.5, height: 1.15),
          ),
          if (from != null)
            Text('from ${rupees(from!)}', style: const TextStyle(color: dealGreen, fontWeight: FontWeight.w700, fontSize: 11.5)),
        ],
      ),
    ),
  );
}

/// One deal, like a product card: the item, how much it saves, its price, what others charge and the laundry.
class DealCard extends StatelessWidget {
  const DealCard(this.deal, {super.key, required this.onTap, this.width = 172});
  final Deal deal;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: hairline)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                Container(
                  height: 92,
                  color: const Color(0xFFF3F5F8),
                  alignment: Alignment.center,
                  child: Icon(serviceIcon(deal.service), size: 42, color: navy),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  child: Tag('Save ${deal.savePercent}%', radius: const BorderRadius.only(bottomRight: Radius.circular(10))),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    deal.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink),
                  ),
                  Text(
                    deal.service,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rupees(deal.shop.price),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: ink),
                            ),
                            Text(
                              rupees(deal.average),
                              semanticsLabel: 'others charge ${rupees(deal.average)}',
                              style: const TextStyle(color: muted, decoration: TextDecoration.lineThrough, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: dealGreen.withValues(alpha: .06),
                          border: Border.all(color: dealGreen),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text('VIEW', style: TextStyle(color: dealGreen, fontWeight: FontWeight.w900, fontSize: 12.5)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'at ${deal.shop.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: deepGold, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Every laundry's price for one item, cheapest first.
Future<void> showPrices(BuildContext context, PriceRow row, {required VoidCallback openCart, Activity? activity}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheet) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .75),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text(
            row.name,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink),
          ),
          Text(
            '${row.service} · ${row.category} · ${row.shops.length} ${row.shops.length == 1 ? 'laundry' : 'laundries'}',
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 8),
          for (final (i, p) in row.shops.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ShopLogo(p.logo, size: 44),
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                [
                  if (p.rating != null) '★ ${p.rating!.toStringAsFixed(1)} (${p.ratings})' else 'New',
                  if (p.km != null) '${NumberFormat('0.#').format(p.km)} km',
                ].join(' · '),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    rupees(p.price),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink),
                  ),
                  if (i == 0 && row.shops.length > 1)
                    const Text(
                      'Lowest',
                      style: TextStyle(color: dealGreen, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                ],
              ),
              onTap: () {
                Navigator.pop(sheet);
                final shop = shopOf(p);
                activity?.openedShop(shop);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => StoreScreen(shop: shop, openCart: openCart),
                  ),
                );
              },
            ),
        ],
      ),
    ),
  ),
);

/// Best deals and every item's prices across laundries.
class DealsTab extends StatefulWidget {
  const DealsTab({super.key, required this.prices, required this.openCart, this.activity});

  /// Kept by the parent and shared with the home page.
  final ValueNotifier<PriceList?> prices;
  final VoidCallback openCart;
  final Activity? activity;

  @override
  State<DealsTab> createState() => _DealsTabState();
}

class _DealsTabState extends State<DealsTab> {
  String _search = '';
  String? _service, _error;
  Place? _place;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _place ??= await Place.known();
      final prices = await loadPrices(_place);
      if (!mounted) return;
      widget.prices.value = prices;
      setState(() => _error = null);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Deals and prices')),
    body: ValueListenableBuilder(
      valueListenable: widget.prices,
      builder: (context, prices, _) {
        if (prices == null) return _error == null ? const Center(child: CircularProgressIndicator()) : ErrorNote(message: _error!, onRetry: _load);
        final rows = prices.find(_search, service: _service);
        final deals = [
          for (final d in prices.deals)
            if (_service == null || d.service == _service) d,
        ];
        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            children: [
              TextField(
                textInputAction: TextInputAction.search,
                onChanged: (s) => setState(() => _search = s.trim()),
                onSubmitted: (s) => widget.activity?.searched(s),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Compare prices: shirt, saree, blanket...'),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final s in [null, ...prices.services.map((s) => s.name)])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: s == null ? null : Icon(serviceIcon(s), size: 18),
                          label: Text(s ?? 'All'),
                          selected: _service == s,
                          onSelected: (_) => setState(() => _service = s),
                        ),
                      ),
                  ],
                ),
              ),
              if (_search.isEmpty && deals.isNotEmpty) ...[
                const SectionTitle('Best deals'),
                Text(
                  'The lowest price for an item when it is at least 15% below what other laundries charge.',
                  style: TextStyle(color: muted.withValues(alpha: .9), fontSize: 13),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, d) in deals.indexed)
                          Padding(
                            padding: EdgeInsets.only(left: i == 0 ? 0 : 12),
                            child: DealCard(
                              d,
                              onTap: () {
                                final row = prices.items.where((r) => r.name == d.name && r.service == d.service).firstOrNull;
                                if (row != null) showPrices(context, row, openCart: widget.openCart, activity: widget.activity);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              SectionTitle(_search.isEmpty ? 'Price list' : '${rows.length} ${rows.length == 1 ? 'item' : 'items'}'),
              if (rows.isEmpty)
                const EmptyNote(icon: Icons.price_check_rounded, title: 'No prices found', detail: 'Try another word or service.')
              else
                for (final r in rows)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: brandTeal.withValues(alpha: .12),
                        child: Icon(serviceIcon(r.service), color: brandTeal),
                      ),
                      title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${r.service} · ${r.category}\n${r.shops.length} ${r.shops.length == 1 ? 'laundry' : 'laundries'}'),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            r.low == r.high ? rupees(r.low) : '${rupees(r.low)} – ${rupees(r.high)}',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: ink),
                          ),
                          if (r.shops.length > 1)
                            const Text(
                              'Compare',
                              style: TextStyle(color: brandBlue, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                      onTap: () => showPrices(context, r, openCart: widget.openCart, activity: widget.activity),
                    ),
                  ),
            ],
          ),
        );
      },
    ),
  );
}
