import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../activity.dart';
import '../art.dart';
import '../models.dart';
import '../place.dart';
import '../prices.dart';
import '../ui.dart';
import 'stores.dart';

const navy = Color(0xFF0F1D36);
const dealGreen = Color(0xFF1A8F4C);

/// A picture for each kind of service, by the words in its name.
IconData serviceIcon(String service) {
  final s = service.toLowerCase();
  if (s.contains('iron') || s.contains('press')) return Icons.iron_outlined;
  if (s.contains('dry')) return Icons.dry_cleaning_outlined;
  if (s.contains('shoe') || s.contains('sneaker')) return Icons.snowshoeing_outlined;
  if (s.contains('curtain') || s.contains('carpet')) return Icons.curtains_outlined;
  if (s.contains('bed') || s.contains('blanket') || s.contains('quilt')) return Icons.bed_outlined;
  if (s.contains('stain') || s.contains('premium') || s.contains('care')) return Icons.auto_awesome_outlined;
  if (s.contains('wash') || s.contains('clean') || s.contains('laundry')) return Icons.local_laundry_service_outlined;
  return Icons.checkroom_outlined;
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

/// A service as a tile on the home page's coloured zone: its name on top, 3D clothes at the bottom,
/// and its lowest price as a tag on the top edge. A tall tile shows larger pictures.
class ServiceTile extends StatelessWidget {
  const ServiceTile({super.key, required this.name, required this.from, required this.colour, required this.onTap, this.tall = false});
  final String name;
  final double? from;

  /// The zone the tile sits on; the tile is a shade lighter.
  final Color colour;
  final VoidCallback onTap;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final (main, second) = Art.forService(name);
    return Semantics(
      button: true,
      label: [name, if (from != null) 'from ${rupees(from!)}'].join(', '),
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(colour, Colors.white, .16)!, Color.lerp(colour, Colors.white, .06)!]),
                    border: Border.all(color: Colors.white.withValues(alpha: .14)),
                  ),
                  child: Column(
                    children: [
                      SizedBox(height: from == null ? 12 : 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          name,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: tall ? 16 : 13.5, height: 1.2),
                        ),
                      ),
                      if (tall && from != null) ...[
                        const SizedBox(height: 14),
                        const Text('Starting at', style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 12)),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(color: dealGreen, borderRadius: BorderRadius.circular(10)),
                          child: Text(
                            rupees(from!),
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                      const Spacer(),
                      SizedBox(
                        height: w * (tall ? .95 : .62),
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.bottomCenter,
                          children: [
                            Positioned(
                              left: w * .08,
                              bottom: 4,
                              child: ArtImage(main, size: w * (tall ? .8 : .56)),
                            ),
                            Positioned(
                              right: w * .06,
                              bottom: 2,
                              child: ArtImage(second, size: w * (tall ? .42 : .34)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (from != null && !tall)
                  Positioned(
                    top: -9,
                    left: 4,
                    right: 4,
                    child: Center(
                      // Shrinks on narrow tiles rather than spilling over the edge.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                color: const Color(0xFF0A1426),
                                padding: const EdgeInsets.fromLTRB(7, 3, 5, 3),
                                child: const Text(
                                  'From',
                                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                                ),
                              ),
                              Container(
                                color: dealGreen,
                                padding: const EdgeInsets.fromLTRB(5, 3, 7, 3),
                                child: Text(
                                  rupees(from!),
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One deal as a product card: a big picture with the saving, the price against what others charge, and the laundry.
class DealCard extends StatelessWidget {
  const DealCard(this.deal, {super.key, required this.onTap, this.width = 172});
  final Deal deal;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: width * .86,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: hairline),
            ),
            child: Stack(
              children: [
                Center(child: ArtImage(Art.forItem(deal.name), size: width * .5)),
                Positioned(
                  left: 0,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: const BoxDecoration(
                      color: Color(0xFF2F6FDE),
                      borderRadius: BorderRadius.only(topLeft: Radius.circular(15), bottomRight: Radius.circular(12)),
                    ),
                    child: Text(
                      'Save ${deal.savePercent}%',
                      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3FBF5),
                      border: Border.all(color: dealGreen, width: 1.2),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Text(
                      'VIEW',
                      style: TextStyle(color: dealGreen, fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            deal.service,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 6,
            children: [
              Text(
                rupees(deal.shop.price),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink),
              ),
              Text(
                rupees(deal.average),
                semanticsLabel: 'others charge ${rupees(deal.average)}',
                style: const TextStyle(color: muted, decoration: TextDecoration.lineThrough, fontSize: 12.5),
              ),
            ],
          ),
          Text(
            deal.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink, height: 1.25),
          ),
          const SizedBox(height: 2),
          Text(
            'at ${deal.shop.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: deepGold, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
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
          Text('${row.service} · ${row.category} · ${row.shops.length} ${row.shops.length == 1 ? 'laundry' : 'laundries'}', style: const TextStyle(color: muted)),
          const SizedBox(height: 8),
          for (final (i, p) in row.shops.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ShopLogo(p.logo, size: 44),
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([if (p.rating != null) '★ ${p.rating!.toStringAsFixed(1)} (${p.ratings})' else 'New', if (p.km != null) '${NumberFormat('0.#').format(p.km)} km'].join(' · ')),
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
                        child: ChoiceChip(avatar: s == null ? null : Icon(serviceIcon(s), size: 18), label: Text(s ?? 'All'), selected: _service == s, onSelected: (_) => setState(() => _service = s)),
                      ),
                  ],
                ),
              ),
              if (_search.isEmpty && deals.isNotEmpty) ...[
                const SectionTitle('Best deals'),
                Text('The lowest price for an item when it is at least 15% below what other laundries charge.', style: TextStyle(color: muted.withValues(alpha: .9), fontSize: 13)),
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
