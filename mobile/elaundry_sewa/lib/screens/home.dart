import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../activity.dart';
import '../api.dart';
import '../models.dart';
import '../place.dart';
import '../prices.dart';
import '../reminders.dart';
import '../state.dart';
import '../ui.dart';
import 'account.dart';
import 'deals.dart';
import 'order_detail.dart';
import 'premium.dart';
import 'rewards.dart';
import 'stores.dart';

/// Shown when the admin has no banner of their own.
const _tips = [
  ('Treat stains early', 'Dab, never rub. Add a note about the stain when you scan.'),
  ('Check the pockets', 'Pens, coins and tissues cause most laundry accidents.'),
  ('Turn jeans inside out', 'They keep their colour for longer.'),
  ('Fold your woollens', 'Hangers stretch sweaters out of shape.'),
  ('Silk likes it gentle', 'Choose gentle care for sarees and silk kurtas.'),
  ('Let shoes and belts rest', 'Air them for a day between uses to keep smells away.'),
];

class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    required this.feed,
    required this.prices,
    required this.openCart,
    required this.openAccount,
    required this.openDeals,
    this.activity,
  });

  /// Kept by the parent, so coming back to this tab shows the last page at once.
  final ValueNotifier<HomeFeed?> feed;
  final ValueNotifier<PriceList?> prices;
  final VoidCallback openCart, openAccount, openDeals;

  /// What the customer does in the app, for suggestions. Null until loaded.
  final Activity? activity;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final _tip = _tips[Random().nextInt(_tips.length)];
  Place? _place;
  Address? _address;
  String? _error;
  Set<String> _hidden = {};

  /// Which clothes word the search box suggests now; it changes every few seconds.
  int _hint = 0;
  Timer? _hints;

  @override
  void initState() {
    super.initState();
    _start();
    _hints = Timer.periodic(const Duration(seconds: 3), (_) => setState(() => _hint++));
  }

  @override
  void dispose() {
    _hints?.cancel();
    super.dispose();
  }

  List<String> get _hintWords {
    final mine = [...?widget.activity?.clothes.keys];
    return {...mine.take(3), 'saree', 'shirt', 'jeans', 'blanket', 'curtains', 'kurta'}.toList();
  }

  Future<void> _start() async {
    _hidden = {...?(await readSaved('hiddenNotes'))?.split('\n')};
    _place = await Place.known();
    await _load();
  }

  Future<void> _load() async {
    try {
      final (feed, addresses) = await (api.home(_place), api.addresses()).wait;
      if (!mounted) return;
      widget.feed.value = feed;
      setState(() {
        _address = addresses.firstOrNull;
        _error = null;
      });
      _loadPrices();
      await reminders.update(feed);
    } on ParallelWaitError catch (e) {
      final (a, b) = e.errors as (AsyncError?, AsyncError?);
      final cause = (a ?? b)?.error;
      if (!mounted) return;
      final message = cause is ApiException ? cause.message : 'Something went wrong. Please try again.';
      widget.feed.value == null ? setState(() => _error = message) : showMessage(context, message);
    }
  }

  /// Prices are an extra: the home page works without them, for example on an older server.
  Future<void> _loadPrices() async {
    try {
      final prices = await loadPrices(_place);
      if (mounted) widget.prices.value = prices;
    } on Exception {
      // Leave the last prices, or none.
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _load();
  }

  void _openShop(Shop shop) {
    widget.activity?.openedShop(shop);
    _open(StoreScreen(shop: shop, openCart: widget.openCart));
  }

  void _search({bool filters = false, String sort = 'top', String? service}) => _open(StoreSearch(
        openCart: widget.openCart,
        place: _place,
        showFilters: filters,
        filter: StoreFilter(sort: sort, service: service),
        onSearch: widget.activity?.searched,
      ));

  Future<void> _findNear() async {
    final place = await Place.ask();
    if (!mounted) return;
    setState(() => _place = place);
    await _load();
  }

  void _hide(Note n) {
    setState(() => _hidden.add(n.id));
    final ids = _hidden.toList();
    save('hiddenNotes', ids.skip(max(0, ids.length - 30)).join('\n'));
  }

  Future<void> _act(Note n, HomeFeed feed) async {
    switch (n.action) {
      case 'rate':
        try {
          final order = await api.order(n.target!);
          if (mounted && await rateOrder(context, order)) await _load();
        } on ApiException catch (e) {
          if (mounted) showMessage(context, e.message);
        }
      case 'offer':
        final offer = feed.products.where((o) => o.id == n.target).firstOrNull;
        if (offer != null) await openOffer(context, offer);
      case 'spin' || 'wallet':
        await _open(const WalletScreen());
      case 'shop':
        final shop = [...feed.near, ...feed.top].where((s) => s.id == n.target).firstOrNull;
        if (shop != null) _openShop(shop);
      default:
        cart.catalog == null ? _search() : _openShop(cart.catalog!.shop);
    }
  }

  void _showNotes(List<Note> notes, HomeFeed feed) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .7),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
              const SectionTitle('For you'),
              if (notes.isEmpty) const Text("You're all caught up.", style: TextStyle(color: muted)),
              for (final n in notes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _noteIcon(n),
                  title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(n.text),
                  onTap: () {
                    Navigator.pop(sheet);
                    _act(n, feed);
                  },
                ),
            ]),
          ),
        ),
      );

  static Widget _noteIcon(Note n) => CircleAvatar(
        backgroundColor: brandYellow.withValues(alpha: .4),
        child: Icon(
          switch (n.action) {
            'rate' => Icons.star_rounded,
            'offer' => Icons.checkroom_rounded,
            'spin' => Icons.casino_rounded,
            'wallet' => Icons.monetization_on_rounded,
            'shop' => Icons.storefront_rounded,
            _ => Icons.local_laundry_service_rounded,
          },
          color: ink,
        ),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: widget.feed,
        builder: (context, feed, _) {
          if (_error != null && feed == null) return SafeArea(child: ErrorNote(message: _error!, onRetry: _load));
          if (feed == null) return const Center(child: CircularProgressIndicator());
          return RefreshIndicator(
            onRefresh: _load,
            child: ValueListenableBuilder(valueListenable: widget.prices, builder: (context, prices, _) => _page(feed, prices)),
          );
        },
      );

  Widget _page(HomeFeed feed, PriceList? prices) {
    final notes = [for (final n in feed.notes) if (!_hidden.contains(n.id)) n];
    final festive = feed.banners.where((b) => b.style == 'festive').firstOrNull;
    final games = [for (final a in feed.apps) if (a.style == 'game') a];
    final apps = [for (final a in feed.apps) if (a.style != 'game') a];
    final activity = widget.activity;
    final suggestions = activity == null ? [for (final p in feed.products) Suggestion(p, null)] : suggest(feed.products, activity);
    return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.zero, children: [
      _header(feed, notes, festive, prices),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (notes.isNotEmpty)
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                contentPadding: const EdgeInsets.only(left: 12, right: 4),
                leading: _noteIcon(notes.first),
                title: Text(notes.first.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(notes.first.text),
                trailing: IconButton(tooltip: 'Hide', icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => _hide(notes.first)),
                onTap: () => _act(notes.first, feed),
              ),
            ),
          ListenableBuilder(listenable: cart, builder: (_, _) => _scanCard()),
          if (prices != null && prices.services.isNotEmpty) ...[
            const SectionTitle('Our services'),
            _serviceGrid(prices),
          ],
          _offers(feed, prices),
          _banners(feed),
          if (suggestions.isNotEmpty) ...[
            SectionTitle(activity == null || activity.isEmpty ? 'Freshen up your wardrobe' : 'Picked for you'),
            _row([for (final s in suggestions) _product(s)]),
            _disclosure,
          ],
          if (prices != null && prices.deals.isNotEmpty) ...[
            SectionTitle('Best deals', trailing: TextButton(onPressed: widget.openDeals, child: const Text('See all'))),
            _row([
              for (final d in prices.deals.take(8))
                DealCard(d, onTap: () {
                  final row = prices.items.where((r) => r.name == d.name && r.service == d.service).firstOrNull;
                  if (row != null) showPrices(context, row, openCart: widget.openCart, activity: activity);
                }),
            ]),
          ],
          if (feed.rewardsOn) ..._rewards(feed, games),
          if (!feed.rewardsOn && games.isNotEmpty) ...[const SectionTitle('Games'), ..._games(games)],
          const SizedBox(height: 8),
          PremiumStrip(onTap: () => _open(const PremiumScreen())),
          SectionTitle('Nearest laundries', trailing: feed.near.isEmpty ? null : TextButton(onPressed: () => _search(sort: 'near'), child: const Text('See all'))),
          if (feed.near.isNotEmpty)
            _row([for (final s in feed.near.take(8)) _shopCard(s)])
          else if (_place == null) ...[
            const Text('Share your location to see the laundries closest to you.', style: TextStyle(color: muted)),
            const SizedBox(height: 8),
            BusyButton(label: 'Find laundries near me', icon: Icons.near_me_outlined, tonal: true, onPressed: _findNear),
          ] else
            const Text('No laundry has shared its location yet.', style: TextStyle(color: muted)),
          SectionTitle('Best laundries', trailing: TextButton(onPressed: _search, child: const Text('See all'))),
          if (feed.top.isEmpty) const Text('No laundries are open yet.', style: TextStyle(color: muted)),
          for (final s in feed.top.take(5)) ShopTile(s, onTap: () => _openShop(s)),
          if (apps.isNotEmpty) ...[
            const SectionTitle('Apps we like'),
            for (final a in apps) _appTile(a),
          ],
        ]),
      ),
    ]);
  }

  Widget _header(HomeFeed feed, List<Note> notes, Offer? festive, PriceList? prices) {
    final address = _address;
    final turnaround = cart.catalog?.turnaround;
    final words = _hintWords;
    final deal = feed.banners.where((b) => b.style == 'deal').firstOrNull;
    const white = TextStyle(color: Colors.white);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: festive == null ? const [navy, brandBlue] : const [Color(0xFF7A1631), Color(0xFF3B0D2E)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 10, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: InkWell(
              onTap: () => _open(const AddressesScreen()),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.bolt_rounded, color: brandYellow, size: 26),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          turnaround == null ? 'Doorstep pickup' : 'Back in ${turnaround.inHours} hours',
                          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ]),
                  Row(children: [
                    Flexible(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: address == null ? 'Hello, ${session.account?.firstName ?? ''}' : address.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                          TextSpan(text: address == null ? ' · Add your address' : ' - ${address.street}, ${address.city}'),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: white,
                      ),
                    ),
                    const Icon(Icons.expand_more_rounded, color: Colors.white),
                  ]),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (feed.rewardsOn) _coinPill(feed),
          IconButton(
            tooltip: 'For you',
            color: Colors.white,
            icon: Badge(isLabelVisible: notes.isNotEmpty, label: Text('${notes.length}'), child: const Icon(Icons.notifications_outlined)),
            onPressed: () => _showNotes(notes, feed),
          ),
          IconButton(tooltip: 'Your account', color: Colors.white, icon: const Icon(Icons.account_circle_outlined, size: 30), onPressed: widget.openAccount),
        ]),
        const SizedBox(height: 12),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: Row(children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _search,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const Icon(Icons.search_rounded, color: muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        child: Text(
                          'Search "${words[_hint % words.length]}"',
                          key: ValueKey(_hint % words.length),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 16),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            Container(width: 1, height: 28, color: const Color(0xFFDFE8F1)),
            _promoChip(feed, deal),
          ]),
        ),
        if (prices != null && prices.services.isNotEmpty) ...[
          const SizedBox(height: 14),
          _serviceTabs(prices),
        ],
        if (festive != null) ...[
          const SizedBox(height: 16),
          InkWell(
            onTap: festive.link == null ? null : () => openOffer(context, festive),
            child: festive.picture == null
                ? Row(children: [
                    const Icon(Icons.celebration_rounded, color: brandYellow, size: 52),
                    const SizedBox(width: 14),
                    Expanded(child: _festiveText(festive)),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // A seasonal picture across the header, like a shop window.
                    ClipRRect(borderRadius: BorderRadius.circular(20), child: AspectRatio(aspectRatio: 2, child: OfferPicture(festive))),
                    const SizedBox(height: 10),
                    _festiveText(festive),
                  ]),
          ),
        ],
      ]),
    );
  }

  Widget _festiveText(Offer festive) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(festive.title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        if (festive.text != null) Text(festive.text!, style: const TextStyle(color: Colors.white, fontSize: 15)),
      ]);

  Widget _coinPill(HomeFeed feed) => Semantics(
        button: true,
        label: '${feed.balance} coins, open rewards',
        excludeSemantics: true,
        child: Material(
          color: const Color(0xFF2A1B5C),
          shape: const StadiumBorder(side: BorderSide(color: brandYellow, width: 1.2)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => _open(const WalletScreen()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.monetization_on_rounded, size: 18, color: brandYellow),
                  const SizedBox(width: 4),
                  Text('${feed.balance}', style: const TextStyle(color: brandYellow, fontSize: 16, fontWeight: FontWeight.w800)),
                ]),
                const Text('COINS', style: TextStyle(color: brandYellow, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      );

  /// The small offer at the end of the search box: a discount banner, else the free spin, else best deals.
  Widget _promoChip(HomeFeed feed, Offer? deal) {
    final (IconData icon, String label, VoidCallback onTap) = deal != null
        ? (Icons.local_offer_rounded, deal.title, () => deal.link == null ? widget.openDeals() : openOffer(context, deal))
        : feed.rewardsOn && feed.canSpin
            ? (Icons.casino_rounded, 'Free spin', () => _open(const WalletScreen()))
            : (Icons.local_offer_rounded, 'Deals', widget.openDeals);
    return InkWell(
      borderRadius: const BorderRadius.horizontal(right: Radius.circular(16)),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 120, minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: const Color(0xFFC2185B), size: 22),
            const SizedBox(width: 6),
            Flexible(
              child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFC2185B), fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ]),
        ),
      ),
    );
  }

  /// Services as tabs under the search box, the customer's most used first.
  Widget _serviceTabs(PriceList prices) {
    final services = widget.activity == null ? prices.services : byUse(prices.services, (s) => s.name, widget.activity!);
    Widget tab(IconData icon, String label, VoidCallback onTap, {bool selected = false}) => InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
            child: Column(children: [
              Icon(icon, color: Colors.white, size: 28),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(color: Colors.white, fontWeight: selected ? FontWeight.w800 : FontWeight.w500)),
              const SizedBox(height: 6),
              Container(height: 3, width: 36, decoration: BoxDecoration(color: selected ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(2))),
            ]),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        tab(Icons.apps_rounded, 'All', _search, selected: true),
        for (final s in services) tab(serviceIcon(s.name), s.name, () => _search(service: s.name)),
        tab(Icons.local_offer_outlined, 'Deals', widget.openDeals),
      ]),
    );
  }

  /// Each service with its lowest price across laundries, three to a row.
  Widget _serviceGrid(PriceList prices) {
    final services = widget.activity == null ? prices.services : byUse(prices.services, (s) => s.name, widget.activity!);
    return LayoutBuilder(builder: (context, box) {
      final width = (box.maxWidth - 2 * 10) / 3;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (i, s) in services.indexed)
          SizedBox(
            width: width,
            child: ServiceTile(name: s.name, from: s.from, colour: tileColours[i % tileColours.length], onTap: () => _search(service: s.name)),
          ),
      ]);
    });
  }

  /// Short offers in a row: discounts from the admin, free spin, coins to spend.
  Widget _offers(HomeFeed feed, PriceList? prices) {
    final discounts = [for (final b in feed.banners) if (b.style == 'deal') b];
    final pills = <Widget>[
      for (final d in discounts) _pill(Icons.local_offer_rounded, d.title, () => d.link == null ? widget.openDeals() : openOffer(context, d)),
      if (feed.rewardsOn && feed.canSpin) _pill(Icons.casino_rounded, 'Free spin: win coins', () => _open(const WalletScreen())),
      if (feed.rewardsOn && feed.adsLeft > 0) _pill(Icons.smart_display_rounded, 'Watch and earn ${feed.coinsPerAd} coins', () => _open(const AdScreen())),
      if (feed.rewardsOn && feed.balance > 0) _pill(Icons.monetization_on_rounded, 'Use ${feed.balance} coins at checkout', widget.openCart),
      if (prices != null && prices.deals.isNotEmpty) _pill(Icons.savings_rounded, 'Save up to ${prices.deals.first.savePercent}% on ${prices.deals.first.name}', widget.openDeals),
    ];
    if (pills.isEmpty) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 16, bottom: 4), child: _row(pills));
  }

  Widget _pill(IconData icon, String text, VoidCallback onTap) => Material(
        color: navy,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: brandYellow, size: 20),
              const SizedBox(width: 8),
              Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, color: Colors.white70, size: 18),
            ]),
          ),
        ),
      );

  List<Widget> _games(List<Offer> games) => [
        for (final g in games)
          Card(
            clipBehavior: Clip.antiAlias,
            color: const Color(0xFF173B2F),
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              leading: ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox.square(dimension: 48, child: OfferPicture(g, icon: Icons.sports_esports_rounded))),
              title: Text(g.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              subtitle: Text([?g.text, 'Sponsored · ${g.store}'].join('\n'), style: const TextStyle(color: Colors.white70)),
              trailing: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: brandYellow, foregroundColor: ink, minimumSize: const Size(64, 40)),
                onPressed: () => openOffer(context, g),
                child: const Text('Play'),
              ),
              onTap: () => openOffer(context, g),
            ),
          ),
      ];

  Widget _appTile(Offer a) => Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox.square(dimension: 48, child: OfferPicture(a, icon: Icons.apps_rounded))),
          title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([?a.text, 'Sponsored · ${a.store}'].join('\n')),
          trailing: const Icon(Icons.open_in_new_rounded, size: 20),
          onTap: () => openOffer(context, a),
        ),
      );

  /// A nearby laundry as a card in a row.
  Widget _shopCard(Shop s) => SizedBox(
        width: 150,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFDFE8F1))),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openShop(s),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ShopLogo(s.logo, size: 56),
                const SizedBox(height: 8),
                Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 2),
                ShopFacts(s, area: false),
              ]),
            ),
          ),
        ),
      );

  /// The laundry in use, ready to scan; or an invitation to choose one.
  Widget _scanCard() {
    final catalog = cart.catalog;
    if (catalog == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Scan, schedule, relax', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 4),
            const Text('Choose a laundry, scan your clothes, and we pick them up and bring them back.', style: TextStyle(color: muted)),
            const SizedBox(height: 14),
            FilledButton.icon(onPressed: _search, icon: const Icon(Icons.storefront_outlined), label: const Text('Choose a laundry')),
          ]),
        ),
      );
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
          leading: ShopLogo(catalog.shop.logo, size: 44),
          title: Text(catalog.shop.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Your laundry · scan clothes for'),
          trailing: TextButton(onPressed: _search, child: const Text('Change')),
          onTap: () => _openShop(catalog.shop),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in catalog.services)
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 48), padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: () => scanFor(context, s, widget.openCart),
                  icon: const Icon(Icons.center_focus_strong_rounded, size: 20),
                  label: Text(s),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

  List<Widget> _rewards(HomeFeed feed, List<Offer> games) {
    Widget tile(IconData icon, Color colour, String title, String text, VoidCallback onTap) => Expanded(
          child: Material(
            color: colour,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icon, size: 34, color: ink),
                  const SizedBox(height: 10),
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
                  Text(text, style: const TextStyle(color: ink, fontSize: 13)),
                ]),
              ),
            ),
          ),
        );
    return [
      const SectionTitle('Play and earn coins'),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          tile(Icons.casino_rounded, brandYellow, 'Spin and win', feed.canSpin ? 'Your free spin is ready' : 'Next spin tomorrow', () => _open(const WalletScreen())),
          const SizedBox(width: 12),
          tile(Icons.smart_display_rounded, const Color(0xFFBFE6EC), 'Watch and earn', feed.adsLeft > 0 ? '+${feed.coinsPerAd} coins, ${feed.adsLeft} left today' : 'No more ads today',
              () => _open(feed.adsLeft > 0 ? const AdScreen() : const WalletScreen())),
        ]),
      ),
      const SizedBox(height: 12),
      ..._games(games),
    ];
  }

  Widget _banners(HomeFeed feed) {
    final own = [for (final b in feed.banners) if (b.style != 'festive') b];
    final width = MediaQuery.sizeOf(context).width - (own.isEmpty ? 32 : 64);
    Widget card(String label, String title, String? text, {Offer? offer}) => SizedBox(
          width: width,
          child: Material(
            color: offer?.style == 'special' ? const Color(0xFFFFE9B8) : const Color(0xFFDDF0E4),
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: offer?.link == null ? null : () => openOffer(context, offer!),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, style: const TextStyle(color: ink, fontSize: 13)),
                      Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
                      if (text != null) Text(text, style: const TextStyle(color: ink)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  offer?.picture == null
                      ? Icon(offer?.style == 'special' ? Icons.local_offer_rounded : Icons.lightbulb_rounded, size: 40, color: ink)
                      : ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox.square(dimension: 72, child: OfferPicture(offer!))),
                ]),
              ),
            ),
          ),
        );
    return _row([
      for (final b in own) card(b.style == 'special' ? 'Special' : 'Tip', b.title, b.text, offer: b),
      card('Tip of the day', _tip.$1, _tip.$2),
    ]);
  }

  Widget _product(Suggestion s) {
    final p = s.offer;
    return SizedBox(
        width: 156,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFDFE8F1))),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => openOffer(context, p),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(aspectRatio: 1, child: OfferPicture(p, icon: Icons.checkroom_rounded)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: ink)),
                  if (s.reason != null) Text(s.reason!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: dealGreen, fontSize: 12, fontWeight: FontWeight.w700)),
                  if (p.text != null) Text(p.text!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text('On ${p.store}', overflow: TextOverflow.ellipsis, style: const TextStyle(color: brandBlue, fontSize: 13, fontWeight: FontWeight.w600)),
                ]),
              ),
            ]),
          ),
        ),
      );
  }

  static const _disclosure = Padding(
    padding: EdgeInsets.only(top: 8, bottom: 4),
    child: Text('Ad. We may earn a commission when you buy through these links.', style: TextStyle(color: muted, fontSize: 12)),
  );

  Widget _row(List<Widget> cards) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, c) in cards.indexed) Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : 12), child: c),
          ]),
        ),
      );
}
