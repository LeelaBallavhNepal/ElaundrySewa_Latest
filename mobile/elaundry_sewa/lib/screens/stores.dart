import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../place.dart';
import '../state.dart';
import '../ui.dart';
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

class ShopTile extends StatelessWidget {
  const ShopTile(this.shop, {super.key, required this.onTap});
  final Shop shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              ShopLogo(shop.logo, size: 60),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(shop.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
                  const SizedBox(height: 3),
                  ShopFacts(shop),
                  if (shop.services.isNotEmpty) Text(shop.services.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 13)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: muted),
            ]),
          ),
        ),
      );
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
        appBar: AppBar(title: const Text('Find a laundry')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(children: [
              Expanded(
                child: TextField(
                  autofocus: !widget.showFilters,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (s) {
                    setState(() => _search = s.trim());
                    widget.onSearch?.call(_search);
                  },
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Laundry, area, shirt, saree...'),
                ),
              ),
              const SizedBox(width: 8),
              Badge(
                isLabelVisible: _filter.changed,
                smallSize: 10,
                child: IconButton.filledTonal(tooltip: 'Filters', icon: const Icon(Icons.tune_rounded), onPressed: _openFilters),
              ),
            ]),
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
                  ? const Center(child: CircularProgressIndicator())
                  : _body(catalog),
          bottomNavigationBar: !mine
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: FilledButton(onPressed: widget.openCart, child: Text('View cart · ${cart.pieces} ${cart.pieces == 1 ? 'piece' : 'pieces'} · ${rupees(cart.subtotal)}')),
                  ),
                ),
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
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ShopLogo(shop.logo, size: 68),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ShopFacts(widget.shop, area: false),
                for (final text in [shop.area, shop.phone, shop.about].nonNulls)
                  Padding(padding: const EdgeInsets.only(top: 4), child: Text(text, style: const TextStyle(color: ink))),
              ]),
            ),
          ]),
        ),
      ),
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
      const SizedBox(height: 12),
      FilledButton.icon(
        icon: const Icon(Icons.center_focus_strong_rounded),
        label: const Text('Scan your clothes'),
        onPressed: () async {
          if (await useShop(context, widget.shop) && mounted) await scanFor(context, service, widget.openCart);
        },
      ),
      const SectionTitle('Prices'),
      for (final MapEntry(key: category, value: items) in categories.entries)
        Card(
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: PageStorageKey('$service/$category'),
              initiallyExpanded: categories.length <= 2,
              title: Text(category, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(items.length == 1 ? '1 item' : '${items.length} items'),
              children: [
                for (final i in items)
                  ListTile(
                    contentPadding: const EdgeInsets.only(left: 16, right: 4),
                    title: Text(i.name),
                    subtitle: Text(rupees(i.price)),
                    trailing: switch (cart.lines[i.id]) {
                      final line? => CountStepper(count: line.count, onChanged: (n) => cart.setCount(i, n)),
                      _ => IconButton(tooltip: 'Add ${i.name}', color: brandBlue, icon: const Icon(Icons.add_circle_outline_rounded), onPressed: () => _add(i)),
                    },
                  ),
              ],
            ),
          ),
        ),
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
