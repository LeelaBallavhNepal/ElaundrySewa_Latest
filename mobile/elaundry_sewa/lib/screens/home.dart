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
        backgroundColor: ivory,
        child: Icon(
          switch (n.action) {
            'rate' => Icons.star_rounded,
            'offer' => Icons.checkroom_rounded,
            'spin' => Icons.casino_rounded,
            'wallet' => Icons.monetization_on_rounded,
            'shop' => Icons.storefront_rounded,
            _ => Icons.local_laundry_service_rounded,
          },
          color: deepGold,
        ),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: widget.feed,
        builder: (context, feed, _) {
          if (_error != null && feed == null) return SafeArea(child: ErrorNote(message: _error!, onRetry: _load));
          return Column(children: [
            // The status bar sits on the brand colour, so the header reads as one block.
            Container(height: MediaQuery.paddingOf(context).top, color: midnight),
            Expanded(
              child: feed == null
                  ? const HomeSkeleton()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ValueListenableBuilder(valueListenable: widget.prices, builder: (context, prices, _) => _page(feed, prices)),
                    ),
            ),
          ]);
        },
      );

  Widget _page(HomeFeed feed, PriceList? prices) {
    final notes = [for (final n in feed.notes) if (!_hidden.contains(n.id)) n];
    final games = [for (final a in feed.apps) if (a.style == 'game') a];
    final apps = [for (final a in feed.apps) if (a.style != 'game') a];
    final activity = widget.activity;
    final suggestions = activity == null ? [for (final p in feed.products) Suggestion(p, null)] : suggest(feed.products, activity);
    final tabs = prices != null && prices.services.isNotEmpty;
    return CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
      SliverToBoxAdapter(child: _header(feed, notes)),
      // The search box and service tabs stay at the top while the page scrolls, as in quick-commerce apps.
      SliverPersistentHeader(
        pinned: true,
        delegate: _PinnedBar(height: tabs ? 132 : 70, child: _searchBar(feed, prices, tabs)),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        sliver: SliverList.list(children: [
          if (notes.isNotEmpty) _noteStrip(notes.first, feed),
          _HeroBanners(cards: _heroCards(feed)),
          const SizedBox(height: 16),
          ListenableBuilder(listenable: cart, builder: (_, _) => _scanCard()),
          if (prices != null && prices.services.isNotEmpty) ...[
            const SectionTitle('Shop by service'),
            _serviceGrid(prices),
          ],
          _offers(feed, prices),
          if (prices != null && prices.deals.isNotEmpty) ...[
            SectionTitle('Best deals', trailing: _seeAll(widget.openDeals)),
            _row([
              for (final d in prices.deals.take(8))
                DealCard(d, width: 156, onTap: () {
                  final row = prices.items.where((r) => r.name == d.name && r.service == d.service).firstOrNull;
                  if (row != null) showPrices(context, row, openCart: widget.openCart, activity: activity);
                }),
            ]),
          ],
          if (suggestions.isNotEmpty) ...[
            SectionTitle(activity == null || activity.isEmpty ? 'Freshen up your wardrobe' : 'Picked for you'),
            _row([for (final s in suggestions) _product(s)]),
            _disclosure,
          ],
          if (feed.rewardsOn) ..._rewards(feed, games),
          if (!feed.rewardsOn && games.isNotEmpty) ...[const SectionTitle('Games'), ..._games(games)],
          const SizedBox(height: 8),
          PremiumStrip(onTap: () => _open(const PremiumScreen())),
          SectionTitle('Laundries near you', trailing: feed.near.isEmpty ? null : _seeAll(() => _search(sort: 'near'))),
          if (feed.near.isNotEmpty)
            _row([for (final s in feed.near.take(8)) _shopCard(s)])
          else if (_place == null) ...[
            const Text('Share your location to see the laundries closest to you.', style: TextStyle(color: muted)),
            const SizedBox(height: 10),
            BusyButton(label: 'Find laundries near me', icon: Icons.near_me_outlined, tonal: true, onPressed: _findNear),
          ] else
            const Text('No laundry has shared its location yet.', style: TextStyle(color: muted)),
          SectionTitle('Best laundries', trailing: _seeAll(_search)),
          if (feed.top.isEmpty) const Text('No laundries are open yet.', style: TextStyle(color: muted)),
          for (final s in feed.top.take(5)) ShopTile(s, onTap: () => _openShop(s)),
          if (apps.isNotEmpty) ...[
            const SectionTitle('Apps we like'),
            for (final a in apps) _appTile(a),
          ],
          const _Footer(),
        ]),
      ),
    ]);
  }

  static Widget _seeAll(VoidCallback onTap) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [Text('See all'), Icon(Icons.chevron_right_rounded, size: 18)]),
      );

  /// The brand header: when clothes come back, where they are picked up, coins, alerts and the account.
  Widget _header(HomeFeed feed, List<Note> notes) {
    final address = _address;
    final turnaround = cart.catalog?.turnaround;
    return Container(
      color: midnight,
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
      child: Row(children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _open(const AddressesScreen()),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('eLaundry Sewa', style: TextStyle(color: champagne, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: .4)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    turnaround == null ? 'Doorstep pickup' : 'Back in ${turnaround.inHours} hours',
                    style: const TextStyle(color: Colors.white, fontSize: 26, height: 1.15, fontWeight: FontWeight.w900),
                  ),
                ),
                const SizedBox(height: 2),
                Row(children: [
                  Flexible(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: address == null ? 'Hello, ${session.account?.firstName ?? ''}' : address.label.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800)),
                        TextSpan(text: address == null ? ' · Add your address' : ' - ${address.street}, ${address.city}'),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 13.5),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 20),
                ]),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 6),
        if (feed.rewardsOn) _coinPill(feed),
        IconButton(
          tooltip: 'For you',
          color: Colors.white,
          icon: Badge(isLabelVisible: notes.isNotEmpty, label: Text('${notes.length}'), child: const Icon(Icons.notifications_none_rounded)),
          onPressed: () => _showNotes(notes, feed),
        ),
        Semantics(
          button: true,
          label: 'Your account',
          excludeSemantics: true,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.openAccount,
            child: CircleAvatar(
              radius: 18,
              backgroundColor: Colors.white.withValues(alpha: .14),
              child: Text(
                (session.account?.firstName ?? '').isEmpty ? '?' : session.account!.firstName.substring(0, 1).toUpperCase(),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
      ]),
    );
  }

  Widget _coinPill(HomeFeed feed) => Semantics(
        button: true,
        label: '${feed.balance} coins, open rewards',
        excludeSemantics: true,
        child: Material(
          color: Colors.white.withValues(alpha: .08),
          shape: const StadiumBorder(side: BorderSide(color: champagne, width: 1.2)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => _open(const WalletScreen()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.monetization_on_rounded, size: 18, color: champagne),
                const SizedBox(width: 4),
                Text('${feed.balance}', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      );

  /// The search box, with an offer at its end, and the service tabs under it.
  Widget _searchBar(HomeFeed feed, PriceList? prices, bool tabs) {
    final words = _hintWords;
    final deal = feed.banners.where((b) => b.style == 'deal').firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 50,
            child: Row(children: [
              Expanded(
                child: InkWell(
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
                  onTap: _search,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(children: [
                      const Icon(Icons.search_rounded, color: ink),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 350),
                          layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                          child: Text(
                            'Search "${words[_hint % words.length]}"',
                            key: ValueKey(_hint % words.length),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: muted, fontSize: 15.5),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              Container(width: 1, height: 26, color: hairline),
              _promoChip(feed, deal),
            ]),
          ),
        ),
      ),
      if (tabs) _serviceTabs(prices!),
    ]);
  }

  /// The small offer at the end of the search box: a discount banner, else the free spin, else best deals.
  Widget _promoChip(HomeFeed feed, Offer? deal) {
    final (IconData icon, String label, VoidCallback onTap) = deal != null
        ? (Icons.local_offer_rounded, deal.title, () => deal.link == null ? widget.openDeals() : openOffer(context, deal))
        : feed.rewardsOn && feed.canSpin
            ? (Icons.casino_rounded, 'Free spin', () => _open(const WalletScreen()))
            : (Icons.local_offer_rounded, 'Deals', widget.openDeals);
    return InkWell(
      borderRadius: const BorderRadius.horizontal(right: Radius.circular(12)),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 116, minHeight: 50),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: dealGreen, size: 20),
            const SizedBox(width: 6),
            Flexible(
              child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: dealGreen, fontWeight: FontWeight.w800, fontSize: 12.5, height: 1.15)),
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
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Icon(icon, color: selected ? champagne : Colors.white, size: 24),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: selected ? FontWeight.w800 : FontWeight.w500)),
              const SizedBox(height: 7),
              Container(height: 3, width: 32, decoration: BoxDecoration(color: selected ? champagne : Colors.transparent, borderRadius: BorderRadius.circular(2))),
            ]),
          ),
        );
    return SizedBox(
      height: 62,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 4), children: [
        tab(Icons.grid_view_rounded, 'All', _search, selected: true),
        for (final s in services) tab(serviceIcon(s.name), s.name, () => _search(service: s.name)),
        tab(Icons.local_offer_outlined, 'Deals', widget.openDeals),
      ]),
    );
  }

  /// Each service with its lowest price across laundries, four to a row.
  Widget _serviceGrid(PriceList prices) {
    final services = widget.activity == null ? prices.services : byUse(prices.services, (s) => s.name, widget.activity!);
    return LayoutBuilder(builder: (context, box) {
      final width = (box.maxWidth - 3 * 10) / 4;
      return Wrap(spacing: 10, runSpacing: 14, children: [
        for (final (i, s) in services.indexed)
          SizedBox(
            width: width,
            child: ServiceTile(name: s.name, from: s.from, colour: tileColours[i % tileColours.length], onTap: () => _search(service: s.name)),
          ),
      ]);
    });
  }

  /// The first note for the customer, as a slim strip they can tap or hide.
  Widget _noteStrip(Note n, HomeFeed feed) => Card(
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.only(bottom: 14),
        child: InkWell(
          onTap: () => _act(n, feed),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(children: [
              _noteIcon(n),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(n.title, style: const TextStyle(fontWeight: FontWeight.w800, color: ink)),
                  Text(n.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 13)),
                ]),
              ),
              IconButton(tooltip: 'Hide', icon: const Icon(Icons.close_rounded, size: 20, color: muted), onPressed: () => _hide(n)),
            ]),
          ),
        ),
      );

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
    return Padding(padding: const EdgeInsets.only(top: 18, bottom: 2), child: _row(pills));
  }

  Widget _pill(IconData icon, String text, VoidCallback onTap) => Material(
        color: Colors.white,
        shape: const StadiumBorder(side: BorderSide(color: hairline)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: deepGold, size: 18),
              const SizedBox(width: 8),
              Text(text, style: const TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right_rounded, color: muted, size: 18),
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
  /// A nearby laundry as a card in a row.
  Widget _shopCard(Shop s) => SizedBox(
        width: 148,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: hairline)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openShop(s),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ShopLogo(s.logo, size: 52),
                const SizedBox(height: 10),
                Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, color: ink, height: 1.2)),
                const SizedBox(height: 4),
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
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.center_focus_strong_rounded, color: deepGold),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Scan, schedule, relax', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink)),
                  SizedBox(height: 2),
                  Text('Choose a laundry, scan your clothes, and we pick them up and bring them back.', style: TextStyle(color: muted, fontSize: 13.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            FilledButton.icon(onPressed: _search, icon: const Icon(Icons.storefront_outlined), label: const Text('Choose a laundry')),
          ]),
        ),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => _openShop(catalog.shop),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 6),
            child: Row(children: [
              ShopLogo(catalog.shop.logo, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(catalog.shop.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink)),
                  const Text('Your laundry · scan clothes for', style: TextStyle(color: muted, fontSize: 13)),
                ]),
              ),
              TextButton(onPressed: _search, child: const Text('Change')),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in catalog.services)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 44), padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: () => scanFor(context, s, widget.openCart),
                icon: const Icon(Icons.center_focus_strong_rounded, size: 19),
                label: Text(s),
              ),
          ]),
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
          tile(Icons.smart_display_rounded, const Color(0xFFE3EAF5), 'Watch and earn', feed.adsLeft > 0 ? '+${feed.coinsPerAd} coins, ${feed.adsLeft} left today' : 'No more ads today',
              () => _open(feed.adsLeft > 0 ? const AdScreen() : const WalletScreen())),
        ]),
      ),
      const SizedBox(height: 12),
      ..._games(games),
    ];
  }

  /// The big swipeable cards near the top: the season's banner, the admin's specials and a laundry tip.
  List<Widget> _heroCards(HomeFeed feed) {
    Widget card({required List<Color> colours, required String label, required String title, String? text, Offer? offer, IconData icon = Icons.lightbulb_rounded, bool dark = false}) {
      final fg = dark ? Colors.white : ink;
      return Material(
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(gradient: LinearGradient(colors: colours, begin: Alignment.topLeft, end: Alignment.bottomRight)),
          child: InkWell(
            onTap: offer?.link == null ? null : () => openOffer(context, offer!),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(label.toUpperCase(), style: TextStyle(color: dark ? champagne : deepGold, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    const SizedBox(height: 4),
                    Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 19, height: 1.15, fontWeight: FontWeight.w900, color: fg)),
                    if (text != null) ...[
                      const SizedBox(height: 4),
                      Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg.withValues(alpha: .85), fontSize: 13.5)),
                    ],
                  ]),
                ),
                const SizedBox(width: 12),
                offer?.picture == null
                    ? Icon(icon, size: 56, color: dark ? champagne : deepGold)
                    : ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox.square(dimension: 92, child: OfferPicture(offer!))),
              ]),
            ),
          ),
        ),
      );
    }

    return [
      for (final b in feed.banners)
        if (b.style == 'festive')
          card(colours: const [Color(0xFF7A1631), Color(0xFF3B0D2E)], label: 'This season', title: b.title, text: b.text, offer: b, icon: Icons.celebration_rounded, dark: true),
      for (final b in feed.banners)
        if (b.style != 'festive')
          card(
            colours: b.style == 'special' || b.style == 'deal' ? const [Color(0xFFF6E7C6), Color(0xFFE9CD92)] : const [Color(0xFFE4F1EA), Color(0xFFCFE6D9)],
            label: switch (b.style) { 'special' => 'Special', 'deal' => 'Offer', _ => 'Tip' },
            title: b.title,
            text: b.text,
            offer: b,
            icon: b.style == 'special' || b.style == 'deal' ? Icons.local_offer_rounded : Icons.lightbulb_rounded,
          ),
      card(colours: const [Color(0xFF1C3157), midnight], label: 'Tip of the day', title: _tip.$1, text: _tip.$2, dark: true),
    ];
  }

  Widget _product(Suggestion s) {
    final p = s.offer;
    return SizedBox(
        width: 156,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: hairline)),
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

/// Keeps the search box and service tabs pinned under the status bar.
class _PinnedBar extends SliverPersistentHeaderDelegate {
  const _PinnedBar({required this.height, required this.child});
  final double height;
  final Widget child;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => Container(
        decoration: BoxDecoration(
          color: midnight,
          boxShadow: [if (overlapsContent || shrinkOffset > 0) BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: child,
      );

  @override
  bool shouldRebuild(_PinnedBar old) => old.height != height || old.child != child;
}

/// Swipeable banner cards with dots under them.
class _HeroBanners extends StatefulWidget {
  const _HeroBanners({required this.cards});
  final List<Widget> cards;

  @override
  State<_HeroBanners> createState() => _HeroBannersState();
}

class _HeroBannersState extends State<_HeroBanners> {
  final _pages = PageController(viewportFraction: .92);
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    return Column(children: [
      SizedBox(
        height: 132,
        // Bleeds to the page edges, so the next card peeks in from the right.
        child: OverflowBox(
          maxWidth: MediaQuery.sizeOf(context).width,
          child: PageView(
            controller: _pages,
            padEnds: false,
            onPageChanged: (i) => setState(() => _page = i),
            children: [
              for (final (i, c) in cards.indexed) Padding(padding: EdgeInsets.only(left: i == 0 ? 16 : 6, right: i == cards.length - 1 ? 16 : 6), child: c),
            ],
          ),
        ),
      ),
      if (cards.length > 1) ...[
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < cards.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == _page ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(color: i == _page ? midnight : const Color(0xFFC9CFD8), borderRadius: BorderRadius.circular(3)),
            ),
        ]),
      ],
    ]);
  }
}

/// A quiet sign-off at the bottom of the home page.
class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(top: 36, bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Fresh clothes,\nright at your door', style: TextStyle(fontSize: 32, height: 1.05, fontWeight: FontWeight.w900, color: Color(0xFFC5CBD4))),
          SizedBox(height: 12),
          Row(children: [
            Opacity(opacity: .45, child: BrandMark(size: 22)),
            SizedBox(width: 8),
            Text('eLaundry Sewa', style: TextStyle(color: Color(0xFF9AA3AF), fontWeight: FontWeight.w700)),
          ]),
        ]),
      );
}

/// The home page's shape in grey while it loads, so it doesn't jump when the content comes.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final onDark = Colors.white.withValues(alpha: .12);
    Widget darkBlock(double w, double h) => Container(width: w, height: h, decoration: BoxDecoration(color: onDark, borderRadius: BorderRadius.circular(8)));
    return ListView(physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero, children: [
      Container(
        color: midnight,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          darkBlock(90, 12),
          const SizedBox(height: 8),
          darkBlock(190, 24),
          const SizedBox(height: 8),
          darkBlock(240, 12),
          const SizedBox(height: 18),
          Container(height: 50, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12))),
          const SizedBox(height: 14),
          Row(children: [for (var i = 0; i < 5; i++) Padding(padding: const EdgeInsets.only(right: 22), child: darkBlock(44, 40))]),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Skeleton(height: 132, radius: 18),
          const SizedBox(height: 20),
          const Skeleton(height: 96, radius: 16),
          const SizedBox(height: 24),
          const Skeleton(width: 140, height: 16, radius: 6),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) => Wrap(spacing: 10, runSpacing: 10, children: [
              for (var i = 0; i < 8; i++) Skeleton(width: (box.maxWidth - 30) / 4, height: (box.maxWidth - 30) / 4, radius: 16),
            ]),
          ),
          const SizedBox(height: 28),
          const Center(child: BrandSpinner(size: 40)),
        ]),
      ),
    ]);
  }
}
