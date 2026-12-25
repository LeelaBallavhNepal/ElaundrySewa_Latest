import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../app_config.dart';
import '../models.dart';
import '../photos.dart';
import '../place.dart';
import '../state.dart';
import '../ui.dart';
import 'cart_bar.dart';
import 'scan.dart';

/// Makes a laundry the cart's laundry, asking first if that empties the cart. False when not changed.
Future<bool> useShop(BuildContext context, Shop shop) async {
  if (shop.id == cart.catalog?.shop.id) return true;
  if (cart.lines.isNotEmpty) {
    final sure = await confirm(context, title: 'Switch to ${shop.name}?', text: 'Prices differ, so your cart will be emptied.', action: 'Switch');
    if (!sure) return false;
  }
  try {
    await cart.choose(shop.id);
    return true;
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e.message);
    return false;
  }
}

/// Opens the scanner for a service, then the cart.
Future<void> scanFor(BuildContext context, String service, VoidCallback openCart) async {
  final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ScanScreen(cart: cart, service: service)));
  if (done ?? false) openCart();
}

/// Rating, distance and area in one line.
class ShopFacts extends StatelessWidget {
  const ShopFacts(this.shop, {super.key, this.area = true});
  final Shop shop;
  final bool area;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: muted, fontSize: 13);
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
      if (shop.rating != null)
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.star_rounded, size: 16, color: coinGold, semanticLabel: 'Rating'),
          Text(' ${shop.rating!.toStringAsFixed(1)} (${shop.ratings})', style: const TextStyle(color: ink, fontSize: 13, fontWeight: FontWeight.w600)),
        ])
      else
        const Text('New', style: style),
      if (shop.km != null) Text('${NumberFormat('0.#').format(shop.km)} km', style: style),
      if (area && shop.area != null) Text(shop.area!, style: style),
    ]);
  }
}

/// A laundry in the list: its picture, name, rating and distance, its services as chips, and Select.
class ShopTile extends StatelessWidget {
  const ShopTile(this.shop, {super.key, required this.onTap});
  final Shop shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: softCard(radius: 16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ShopPicture(shop.logo, size: 104),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(shop.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: ink, height: 1.2)),
                  const SizedBox(height: 4),
                  Row(children: [
                    const Icon(Icons.star_rounded, size: 17, color: Color(0xFFF2B01E), semanticLabel: 'Rating'),
                    const SizedBox(width: 2),
                    shop.rating == null
                        ? const Text('New', style: TextStyle(color: muted, fontSize: 13))
                        : Text.rich(TextSpan(children: [
                            TextSpan(text: shop.rating!.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w700, color: ink)),
                            TextSpan(text: ' (${shop.ratings})', style: const TextStyle(color: muted)),
                          ]), style: const TextStyle(fontSize: 13)),
                    const Spacer(),
                    if (shop.km != null) ...[
                      const Icon(Icons.location_on_outlined, size: 15, color: ink),
                      Text('${NumberFormat('0.#').format(shop.km)} km', style: const TextStyle(color: ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ],
                  ]),
                  if (shop.services.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final s in shop.services.take(3))
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: const Color(0xFFF1EFEA), borderRadius: BorderRadius.circular(8)),
                          child: Text(s, style: const TextStyle(fontSize: 11.5, color: ink)),
                        ),
                    ]),
                  ],
                  const SizedBox(height: 8),
                  Row(children: [
                    const Icon(Icons.local_shipping_outlined, size: 16, color: muted),
                    const SizedBox(width: 4),
                    const Expanded(child: Text('Pickup & delivery', style: TextStyle(color: muted, fontSize: 12))),
                    FilledButton(
                      onPressed: onTap,
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 16), visualDensity: VisualDensity.compact),
                      child: const Text('Select'),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// A laundry's picture as a rounded photo-sized square: its logo on the brand's teal when that is all it has.
class ShopPicture extends StatelessWidget {
  const ShopPicture(this.path, {super.key, required this.size, this.height});
  final String? path;
  final double size;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final h = height ?? size;
    // Until the laundry adds its own picture: a storefront in the list, the inside of a shop on its wide banner.
    final stand = Image.asset(size > h * 1.4 ? Photos.storeInside : Photos.storefront, fit: BoxFit.cover, excludeFromSemantics: true);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: size,
        height: h,
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF4EEE3), Color(0xFFE6DCCB)])),
        child: path == null
            ? stand
            : Image.network('$apiBaseUrl/api/mobile/$path', fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => stand),
      ),
    );
  }
}

class StoreFilter {
  const StoreFilter({this.sort = 'top', this.service, this.minRating});
  final String sort;
  final String? service;
  final double? minRating;

  bool get changed => service != null || minRating != null;
  String get query => ['sort=$sort', if (service != null) 'service=${Uri.encodeQueryComponent(service!)}', if (minRating != null) 'minRating=$minRating'].join('&');
}

/// Finds laundries by name, area, clothes or service.
class StoreSearch extends StatefulWidget {
  const StoreSearch({super.key, required this.openCart, this.place, this.filter = const StoreFilter(), this.showFilters = false, this.onSearch});
  final VoidCallback openCart;

  /// Told each search, so the app can suggest things the customer looks for.
  final ValueChanged<String>? onSearch;
  final Place? place;
  final StoreFilter filter;

  /// Opened from the filter button instead of the search box.
  final bool showFilters;

  @override
  State<StoreSearch> createState() => _StoreSearchState();
}

class _StoreSearchState extends State<StoreSearch> {
  String _search = '';
  late StoreFilter _filter = widget.filter;
  late Place? _place = widget.place;

  @override
  void initState() {
    super.initState();
    if (widget.showFilters) WidgetsBinding.instance.addPostFrameCallback((_) => _openFilters());
  }

  Future<void> _openFilters() async {
    final filter = await showModalBottomSheet<StoreFilter>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _FilterSheet(_filter));
    if (filter == null || !mounted) return;
    if (filter.sort == 'near' && _place == null) {
      try {
        _place = await Place.ask();
      } on ApiException catch (e) {
        if (mounted) showMessage(context, e.message);
        return;
      }
    }
    if (mounted) setState(() => _filter = filter);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_filter.sort == 'near' || _place != null ? 'Nearby laundries' : 'Laundries')),
        bottomNavigationBar: CartBarSlot(onTap: widget.openCart),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              textInputAction: TextInputAction.search,
              onSubmitted: (s) {
                setState(() => _search = s.trim());
                widget.onSearch?.call(_search);
              },
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                prefixIcon: const Icon(Icons.search_rounded, color: ink),
                hintText: 'Search laundry near you',
                suffixIcon: Badge(
                  isLabelVisible: _filter.changed,
                  smallSize: 9,
                  alignment: const Alignment(.4, -.5),
                  child: IconButton(tooltip: 'Filters', icon: const Icon(Icons.tune_rounded, color: ink), onPressed: _openFilters),
                ),
              ),
            ),
          ),
          Expanded(
            child: LoadedList<Shop>(
              key: ValueKey('$_search ${_filter.query}'),
              load: () async => [
                for (final s in await api.get('shops?search=${Uri.encodeQueryComponent(_search)}&${_filter.query}${_place == null ? '' : '&${_place!.query}'}')) Shop.fromJson(s),
              ],
              empty: const EmptyNote(icon: Icons.storefront_outlined, title: 'No laundry matches', detail: 'Try another word or fewer filters.'),
              itemBuilder: (context, shop, _) => ShopTile(
                shop,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(shop: shop, openCart: widget.openCart))),
              ),
            ),
          ),
        ]),
      );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet(this.filter);
  final StoreFilter filter;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String _sort = widget.filter.sort;
  late String? _service = widget.filter.service;
  late double? _minRating = widget.filter.minRating;

  Widget _group<T>(String title, Map<T, String> options, T selected, ValueChanged<T> onSelected) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionTitle(title),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final MapEntry(key: value, value: label) in options.entries)
            ChoiceChip(label: Text(label), selected: value == selected, onSelected: (_) => setState(() => onSelected(value))),
        ]),
      ]);

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _group('Show first', const {'top': 'Best rated', 'near': 'Nearest', 'orders': 'Most orders'}, _sort, (v) => _sort = v),
            _group<String?>('Service', const {null: 'Any', 'Wash & clean': 'Wash & clean', 'Iron only': 'Iron only'}, _service, (v) => _service = v),
            _group<double?>('Rating', {null: 'Any', 4.0: '4 stars and up', 3.0: '3 stars and up'}, _minRating, (v) => _minRating = v),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, StoreFilter(sort: _sort, service: _service, minRating: _minRating)),
                child: const Text('Show laundries'),
              ),
            ),
          ]),
        ),
      );
}

/// One laundry: what it offers, its prices and what customers say.
class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key, required this.shop, required this.openCart});
  final Shop shop;
  final VoidCallback openCart;

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  Catalog? _catalog;
  Json? _ratings;
  String? _error, _service;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final catalog = await api.catalog(widget.shop.id);
      final ratings = await api.get('shops/${widget.shop.id}/ratings');
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _ratings = ratings;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _add(CatalogItem item) async {
    if (await useShop(context, widget.shop)) cart.add(item, 1);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        final mine = cart.catalog?.shop.id == widget.shop.id && cart.lines.isNotEmpty;
        return Scaffold(
          appBar: AppBar(title: Text(widget.shop.name)),
          body: _error != null
              ? ErrorNote(message: _error!, onRetry: _load)
              : catalog == null
                  ? const PageLoader()
                  : _body(catalog),
          bottomNavigationBar: mine ? CartBarSlot(onTap: widget.openCart) : null,
        );
      },
    );
  }

  Widget _body(Catalog catalog) {
    final shop = catalog.shop;
    final service = catalog.services.contains(_service) ? _service! : catalog.services.first;
    final categories = <String, List<CatalogItem>>{};
    for (final i in catalog.items.where((i) => i.service == service)) {
      categories.putIfAbsent(i.category, () => []).add(i);
    }
    final latest = _ratings!['latest'] as List<dynamic>;
    return ListView(padding: const EdgeInsets.all(16), children: [
      // The laundry's picture across the top, then its rating, distance and area.
      LayoutBuilder(builder: (context, box) => ShopPicture(shop.logo, size: box.maxWidth, height: box.maxWidth * .5)),
      const SizedBox(height: 12),
      Row(children: [
        const Icon(Icons.star_rounded, size: 20, color: Color(0xFFF2B01E), semanticLabel: 'Rating'),
        const SizedBox(width: 4),
        Text(
          widget.shop.rating == null ? 'New' : '${widget.shop.rating!.toStringAsFixed(1)} (${widget.shop.ratings} reviews)',
          style: const TextStyle(fontWeight: FontWeight.w600, color: ink),
        ),
        const Spacer(),
        if (widget.shop.km != null || shop.area != null) ...[
          const Icon(Icons.location_on_outlined, size: 18, color: ink),
          const SizedBox(width: 2),
          Flexible(
            child: Text(
              [if (widget.shop.km != null) '${NumberFormat('0.#').format(widget.shop.km)} km', ?shop.area].join('  •  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: ink),
            ),
          ),
        ],
      ]),
      // What customers said about garment care, speed and service, once someone has rated them.
      if ([for (final k in ['care', 'speed', 'service']) _ratings![k]].nonNulls.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final (k, label) in [('care', 'Garment care'), ('speed', 'Speed'), ('service', 'Service')])
                if (_ratings![k] case final num score)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: const Color(0xFFFFF6E2), borderRadius: BorderRadius.circular(20)),
                    child: Text('$label ${score.toStringAsFixed(1)}', style: const TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 12.5)),
                  ),
            ],
          ),
        ),
      for (final text in [shop.phone, shop.about].nonNulls) Padding(padding: const EdgeInsets.only(top: 4), child: Text(text, style: const TextStyle(color: muted))),
      const SizedBox(height: 14),
      // With photo scanning off, the price list below is the way to add clothes, so there is no button to scan.
      if (appConfig.photoScan)
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          icon: const Icon(Icons.center_focus_strong_rounded),
          label: const Text('Scan your clothes'),
          onPressed: () async {
            if (await useShop(context, widget.shop) && mounted) await scanFor(context, service, widget.openCart);
          },
        ),
      if (catalog.services.length > 1) ...[
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final s in catalog.services)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(label: Text(s), selected: s == service, onSelected: (_) => setState(() => _service = s)),
              ),
          ]),
        ),
      ],
      const GroupTitle('Add clothes'),
      for (final (n, MapEntry(key: category, value: items)) in categories.entries.indexed) ...[
        if (categories.length > 1)
          Padding(
            padding: EdgeInsets.only(top: n == 0 ? 0 : 16, bottom: 10),
            child: Text('$category · ${items.length == 1 ? '1 item' : '${items.length} items'}', style: const TextStyle(color: muted, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        TileGrid(minTileWidth: 76, children: [
          for (final i in items)
            PictureTile(
              name: i.name,
              lines: [Text(rupees(i.price), style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 13.5))],
              action: AddButton(
                label: i.name,
                wide: true,
                count: cart.lines[i.id]?.count ?? 0,
                onAdd: () => _add(i),
                onChanged: (n) => cart.setCount(i, n),
              ),
            ),
        ]),
      ],
      const SizedBox(height: 8),
      SectionTitle('What customers say', trailing: latest.isEmpty ? null : Text('${_ratings!['average']} from ${_ratings!['count']}', style: const TextStyle(color: muted))),
      if (latest.isEmpty) const Text('No ratings yet.', style: TextStyle(color: muted)),
      for (final r in latest.take(10))
        Card(
          child: ListTile(
            title: Row(children: [
              Expanded(child: Text(r['name'], style: const TextStyle(fontWeight: FontWeight.w700))),
              Stars(r['stars']),
            ]),
            subtitle: Text([?r['comment'] as String?, DateFormat('d MMM yyyy').format(DateTime.parse(r['at']))].join('\n')),
          ),
        ),
    ]);
  }
}
