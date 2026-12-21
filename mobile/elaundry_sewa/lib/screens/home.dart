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
  const HomeTab({super.key, required this.feed, required this.prices, required this.openCart, required this.openAccount, required this.openDeals, this.activity});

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

  void _search({bool filters = false, String sort = 'top', String? service}) => _open(
    StoreSearch(
      openCart: widget.openCart,
      place: _place,
      showFilters: filters,
      filter: StoreFilter(sort: sort, service: service),
      onSearch: widget.activity?.searched,
    ),
  );

  Future<void> _findNear() async {
    final place = await Place.ask();
    if (!mounted) return;
    setState(() => _place = place);
    await _load();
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
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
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
          ],
        ),
      ),
    ),
  );

  static Widget _noteIcon(Note n) => CircleAvatar(
    backgroundColor: ivory,
    child: Icon(switch (n.action) {
      'rate' => Icons.star_rounded,
      'offer' => Icons.checkroom_rounded,
      'spin' => Icons.casino_rounded,
      'wallet' => Icons.monetization_on_rounded,
      'shop' => Icons.storefront_rounded,
      _ => Icons.local_laundry_service_rounded,
    }, color: deepGold),
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.feed,
    builder: (context, feed, _) {
      if (_error != null && feed == null) {
        return SafeArea(
          child: ErrorNote(message: _error!, onRetry: _load),
        );
      }
      return ColoredBox(
        color: Colors.white,
        child: Column(
          children: [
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
          ],
        ),
      );
    },
  );

  Widget _page(HomeFeed feed, PriceList? prices) {
    final notes = [
      for (final n in feed.notes)
        if (!_hidden.contains(n.id)) n,
    ];
    final games = [
      for (final a in feed.apps)
        if (a.style == 'game') a,
    ];
    final apps = [
      for (final a in feed.apps)
        if (a.style != 'game') a,
    ];
    final activity = widget.activity;
    final suggestions = activity == null ? [for (final p in feed.products) Suggestion(p, null)] : suggest(feed.products, activity);
    const gap = SizedBox(height: 28);
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: _header(feed, notes)),
        // The search box stays at the top while the page scrolls, as in quick-commerce apps.
        SliverPersistentHeader(pinned: true, delegate: _PinnedBar(height: 70, child: _searchBar())),
        // A rounded edge where the white page meets the header.
        SliverToBoxAdapter(
          child: Container(
            color: midnight,
            child: Container(
              height: 22,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 110),
          sliver: SliverList.list(
            children: _margins([
              _FullBleed(child: _HeroBanners(cards: _heroCards(feed))),
              gap,
              ListenableBuilder(listenable: cart, builder: (_, _) => _scanCard()),
              if (prices != null && prices.services.isNotEmpty) ...[gap, const SectionTitle('Services'), _serviceGrid(prices)],
              _offers(feed, prices),
              if (prices != null && prices.deals.isNotEmpty) ...[
                gap,
                SectionTitle('Best prices near you', trailing: _seeAll(widget.openDeals)),
                _row([
                  for (final d in prices.deals.take(8))
                    DealCard(
                      d,
                      width: 158,
                      onTap: () {
                        final row = prices.items.where((r) => r.name == d.name && r.service == d.service).firstOrNull;
                        if (row != null) showPrices(context, row, openCart: widget.openCart, activity: activity);
                      },
                    ),
                ]),
              ],
              if (suggestions.isNotEmpty) ...[
                gap,
                SectionTitle(activity == null || activity.isEmpty ? 'Care for your clothes' : 'Picked for you'),
                _row([for (final s in suggestions) _product(s)]),
                _disclosure,
              ],
              if (feed.rewardsOn) ...[gap, ..._rewards(feed, games)],
              if (!feed.rewardsOn && games.isNotEmpty) ...[gap, const SectionTitle('Games'), ..._games(games)],
              gap,
              PremiumStrip(onTap: () => _open(const PremiumScreen())),
              gap,
              SectionTitle('Laundries near you', trailing: feed.near.isEmpty ? null : _seeAll(() => _search(sort: 'near'))),
              if (feed.near.isNotEmpty)
                _row([for (final s in feed.near.take(8)) _shopCard(s)])
              else if (_place == null) ...[
                const Text('Share your location to see the laundries closest to you.', style: TextStyle(color: muted)),
                const SizedBox(height: 12),
                BusyButton(label: 'Find laundries near me', icon: Icons.near_me_outlined, tonal: true, onPressed: _findNear),
              ] else
                const Text('No laundry has shared its location yet.', style: TextStyle(color: muted)),
              gap,
              SectionTitle('Top rated', trailing: _seeAll(_search)),
              if (feed.top.isEmpty) const Text('No laundries are open yet.', style: TextStyle(color: muted)),
              for (final (i, s) in feed.top.take(5).indexed) ...[if (i > 0) const Divider(height: 1, color: hairline), _shopRow(s)],
              if (apps.isNotEmpty) ...[gap, const SectionTitle('Apps we like'), for (final a in apps) _appTile(a)],
              const _Footer(),
            ]),
          ),
        ),
      ],
    );
  }

  /// Gives everything but the full-width rows the page's side margins.
  static List<Widget> _margins(List<Widget> children) => [for (final c in children) c is _FullBleed ? c : Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: c)];

  static Widget _seeAll(VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6)),
    child: const Text('See all'),
  );

  /// The brand header: the wordmark, when clothes come back, where they are picked up, coins, alerts and the account.
  Widget _header(HomeFeed feed, List<Note> notes) {
    final address = _address;
    final turnaround = cart.catalog?.turnaround;
    return Container(
      color: midnight,
      child: Stack(
        children: [
          // The mark, large and faint, as a watermark.
          const Positioned(right: -40, bottom: -56, child: Opacity(opacity: .05, child: BrandMark(size: 170, onDark: true))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Image.asset('assets/logo-on-dark.png', height: 17, alignment: Alignment.centerLeft, excludeFromSemantics: true),
                      const SizedBox(height: 14),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          turnaround == null ? 'Doorstep pickup' : 'Back in ${turnaround.inHours} hours',
                          style: const TextStyle(color: ivory, fontSize: 25, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.5),
                        ),
                      ),
                      const SizedBox(height: 4),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _open(const AddressesScreen()),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              const Icon(Icons.place_rounded, color: champagne, size: 16),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: address == null ? 'Hello, ${session.account?.firstName ?? ''}' : address.label,
                                        style: const TextStyle(fontWeight: FontWeight.w700, color: ivory),
                                      ),
                                      TextSpan(text: address == null ? '  ·  Add your address' : '  ·  ${address.street}, ${address.city}'),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xB3F8F4EC), fontSize: 13),
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xB3F8F4EC), size: 18),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (feed.rewardsOn) _coinPill(feed),
                    IconButton(
                      tooltip: 'For you',
                      color: ivory,
                      icon: Badge(
                        isLabelVisible: notes.isNotEmpty,
                        backgroundColor: champagne,
                        textColor: midnight,
                        label: Text('${notes.length}'),
                        child: const Icon(Icons.notifications_none_rounded, size: 24),
                      ),
                      onPressed: () => _showNotes(notes, feed),
                    ),
                    Semantics(
                      button: true,
                      label: 'Your account',
                      excludeSemantics: true,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: widget.openAccount,
                        child: Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: champagne.withValues(alpha: .7)),
                            color: Colors.white.withValues(alpha: .06),
                          ),
                          child: Text(
                            (session.account?.firstName ?? '').isEmpty ? '?' : session.account!.firstName.substring(0, 1).toUpperCase(),
                            style: const TextStyle(color: ivory, fontWeight: FontWeight.w700, fontSize: 15),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _coinPill(HomeFeed feed) => Semantics(
    button: true,
    label: '${feed.balance} coins, open rewards',
    excludeSemantics: true,
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: () => _open(const WalletScreen()),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: ShapeDecoration(color: Colors.white.withValues(alpha: .07), shape: const StadiumBorder()),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.monetization_on_rounded, size: 17, color: champagne),
            const SizedBox(width: 5),
            Text(
              '${feed.balance}',
              style: const TextStyle(color: ivory, fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );

  /// A plain search box with a hint that changes every few seconds.
  Widget _searchBar() {
    final words = _hintWords;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _search,
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                const SizedBox(width: 16),
                const Icon(Icons.search_rounded, color: ink, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                    child: Text(
                      'Search "${words[_hint % words.length]}"',
                      key: ValueKey(_hint % words.length),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: muted, fontSize: 15),
                    ),
                  ),
                ),
                Container(width: 1, height: 22, color: hairline),
                const SizedBox(width: 14),
                const Icon(Icons.tune_rounded, color: deepGold, size: 20),
                const SizedBox(width: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Each service with its lowest price across laundries, four to a row.
  Widget _serviceGrid(PriceList prices) {
    final services = widget.activity == null ? prices.services : byUse(prices.services, (s) => s.name, widget.activity!);
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth - 3 * 12) / 4;
        return Wrap(
          spacing: 12,
          runSpacing: 18,
          children: [
            for (final s in services)
              SizedBox(
                width: width,
                child: ServiceTile(
                  name: s.name,
                  from: s.from,
                  colour: ivory,
                  onTap: () => _search(service: s.name),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Short offers in a row: discounts from the admin, free spin, coins to spend.
  Widget _offers(HomeFeed feed, PriceList? prices) {
    final discounts = [
      for (final b in feed.banners)
        if (b.style == 'deal') b,
    ];
    final pills = <Widget>[
      for (final d in discounts) _pill(Icons.local_offer_outlined, d.title, () => d.link == null ? widget.openDeals() : openOffer(context, d)),
      if (feed.rewardsOn && feed.canSpin) _pill(Icons.casino_outlined, 'Free spin: win coins', () => _open(const WalletScreen())),
      if (feed.rewardsOn && feed.adsLeft > 0) _pill(Icons.smart_display_outlined, 'Watch and earn ${feed.coinsPerAd} coins', () => _open(const AdScreen())),
      if (feed.rewardsOn && feed.balance > 0) _pill(Icons.monetization_on_outlined, 'Use ${feed.balance} coins at checkout', widget.openCart),
    ];
    if (pills.isEmpty) return const SizedBox.shrink();
    return _FullBleed(
      child: Padding(padding: const EdgeInsets.only(top: 24), child: _row(pills, gap: 10)),
    );
  }

  Widget _pill(IconData icon, String text, VoidCallback onTap) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: deepGold, size: 18),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ],
      ),
    ),
  );

  List<Widget> _games(List<Offer> games) => [
    for (final g in games)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Pressable(
          onTap: () => openOffer(context, g),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: softCard(),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(dimension: 48, child: OfferPicture(g, icon: Icons.sports_esports_outlined)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.title,
                        style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
                      ),
                      Text([?g.text, 'Sponsored · ${g.store}'].join('\n'), style: const TextStyle(color: muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 38), padding: const EdgeInsets.symmetric(horizontal: 18)),
                  onPressed: () => openOffer(context, g),
                  child: const Text('Play'),
                ),
              ],
            ),
          ),
        ),
      ),
  ];

  Widget _appTile(Offer a) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(dimension: 48, child: OfferPicture(a, icon: Icons.apps_rounded)),
    ),
    title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text([?a.text, 'Sponsored · ${a.store}'].join('\n')),
    trailing: const Icon(Icons.open_in_new_rounded, size: 18, color: muted),
    onTap: () => openOffer(context, a),
  );

  /// A nearby laundry as a card in a row.
  Widget _shopCard(Shop s) => Pressable(
    onTap: () => _openShop(s),
    child: Container(
      width: 150,
      padding: const EdgeInsets.all(14),
      decoration: softCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShopLogo(s.logo, size: 48),
          const SizedBox(height: 12),
          Text(
            s.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, color: ink, height: 1.25),
          ),
          const SizedBox(height: 4),
          ShopFacts(s, area: false),
        ],
      ),
    ),
  );

  /// A top laundry as a quiet row, with no box around it.
  Widget _shopRow(Shop s) => InkWell(
    onTap: () => _openShop(s),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          ShopLogo(s.logo, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: ink),
                ),
                const SizedBox(height: 2),
                ShopFacts(s),
                if (s.services.isNotEmpty)
                  Text(
                    s.services.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 12.5),
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: Color(0xFFB4BBC6)),
        ],
      ),
    ),
  );

  /// The laundry in use, ready to scan; or an invitation to choose one.
  Widget _scanCard() {
    final catalog = cart.catalog;
    if (catalog == null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: softCard(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.center_focus_strong_outlined, color: deepGold),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scan, schedule, relax',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink),
                      ),
                      SizedBox(height: 2),
                      Text('Choose a laundry, scan your clothes, and we pick them up and bring them back.', style: TextStyle(color: muted, fontSize: 13, height: 1.35)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _search, child: const Text('Choose a laundry')),
          ],
        ),
      );
    }
    return Container(
      decoration: softCard(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _openShop(catalog.shop),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 6, 6),
              child: Row(
                children: [
                  ShopLogo(catalog.shop.logo, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'YOUR LAUNDRY',
                          style: TextStyle(color: deepGold, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1),
                        ),
                        Text(
                          catalog.shop.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: ink),
                        ),
                      ],
                    ),
                  ),
                  TextButton(onPressed: _search, child: const Text('Change')),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in catalog.services)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      side: const BorderSide(color: hairline, width: 1.2),
                    ),
                    onPressed: () => scanFor(context, s, widget.openCart),
                    icon: const Icon(Icons.center_focus_strong_outlined, size: 18, color: deepGold),
                    label: Text('Scan for $s', style: const TextStyle(fontSize: 14)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _rewards(HomeFeed feed, List<Offer> games) {
    Widget tile(IconData icon, String title, String text, VoidCallback onTap) => Expanded(
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: softCard(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, size: 22, color: deepGold),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ink),
              ),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(color: muted, fontSize: 12.5)),
            ],
          ),
        ),
      ),
    );
    return [
      const SectionTitle('Play and earn coins'),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tile(Icons.casino_outlined, 'Spin and win', feed.canSpin ? 'Your free spin is ready' : 'Next spin tomorrow', () => _open(const WalletScreen())),
            const SizedBox(width: 12),
            tile(
              Icons.smart_display_outlined,
              'Watch and earn',
              feed.adsLeft > 0 ? '+${feed.coinsPerAd} coins, ${feed.adsLeft} left today' : 'No more ads today',
              () => _open(feed.adsLeft > 0 ? const AdScreen() : const WalletScreen()),
            ),
          ],
        ),
      ),
      ..._games(games),
    ];
  }

  /// The big swipeable cards near the top: the season's banner, the admin's specials and a laundry tip, all in the brand's colours.
  List<Widget> _heroCards(HomeFeed feed) {
    Widget card({required String label, required String title, String? text, Offer? offer, IconData icon = Icons.lightbulb_outline_rounded, bool dark = true}) {
      final fg = dark ? ivory : ink;
      return Pressable(
        onTap: offer?.link == null ? null : () => openOffer(context, offer!),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(colors: dark ? const [Color(0xFF213A66), midnight] : const [Color(0xFFFBF6EC), Color(0xFFF0E3C8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -24,
                bottom: -30,
                child: Opacity(
                  opacity: dark ? .08 : .07,
                  child: BrandMark(size: 150, onDark: dark),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 18, 18),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            label.toUpperCase(),
                            style: TextStyle(color: dark ? champagne : deepGold, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.4),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 19, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -.3, color: fg),
                          ),
                          if (text != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: fg.withValues(alpha: .75), fontSize: 13, height: 1.35),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (offer?.picture != null) ...[
                      const SizedBox(width: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox.square(dimension: 88, child: OfferPicture(offer!)),
                      ),
                    ] else ...[
                      const SizedBox(width: 12),
                      Icon(icon, size: 34, color: dark ? champagne : deepGold),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return [
      for (final b in feed.banners)
        if (b.style == 'festive') card(label: 'This season', title: b.title, text: b.text, offer: b, icon: Icons.auto_awesome_outlined),
      for (final b in feed.banners)
        if (b.style != 'festive')
          card(
            label: switch (b.style) {
              'special' => 'Special',
              'deal' => 'Offer',
              _ => 'Tip',
            },
            title: b.title,
            text: b.text,
            offer: b,
            icon: b.style == 'special' || b.style == 'deal' ? Icons.local_offer_outlined : Icons.lightbulb_outline_rounded,
            dark: false,
          ),
      card(label: 'Tip of the day', title: _tip.$1, text: _tip.$2, dark: false),
    ];
  }

  Widget _product(Suggestion s) {
    final p = s.offer;
    return Pressable(
      onTap: () => openOffer(context, p),
      child: SizedBox(
        width: 140,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 1,
                child: p.picture == null
                    ? Container(
                        color: ivory,
                        alignment: Alignment.center,
                        child: const Icon(Icons.checkroom_outlined, color: deepGold, size: 34),
                      )
                    : OfferPicture(p, icon: Icons.checkroom_outlined),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              p.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, color: ink, fontSize: 13.5, height: 1.3),
            ),
            if (s.reason != null)
              Text(
                s.reason!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: deepGold, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            const SizedBox(height: 2),
            Text(
              'On ${p.store}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  static const _disclosure = Padding(
    padding: EdgeInsets.only(top: 10),
    child: Text('Ad. We may earn a commission when you buy through these links.', style: TextStyle(color: muted, fontSize: 11.5)),
  );

  /// Cards in a row that scrolls sideways, edge to edge, with the first card on the page's margin.
  Widget _row(List<Widget> cards, {double gap = 14}) => _FullBleed(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, c) in cards.indexed)
              Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : gap),
                child: c,
              ),
          ],
        ),
      ),
    ),
  );
}

/// A part of the home page that runs to the screen's edges, with no side margins.
class _FullBleed extends StatelessWidget {
  const _FullBleed({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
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
  final _pages = PageController(viewportFraction: .9);
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    return Column(
      children: [
        SizedBox(
          height: 148,
          // Bleeds to the page edges, so the next card peeks in from the right.
          child: PageView(
            controller: _pages,
            padEnds: false,
            onPageChanged: (i) => setState(() => _page = i),
            children: [
              for (final (i, c) in cards.indexed)
                Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 20 : 6, right: i == cards.length - 1 ? 20 : 6),
                  child: c,
                ),
            ],
          ),
        ),
        if (cards.length > 1) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < cards.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 16 : 5,
                  height: 5,
                  decoration: BoxDecoration(color: i == _page ? midnight : const Color(0xFFD5D9E0), borderRadius: BorderRadius.circular(3)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// A quiet sign-off at the bottom of the home page.
class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 44, bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Fresh clothes,\nright at your door.',
          style: TextStyle(fontSize: 30, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: -.8, color: Color(0xFFD3D8DF)),
        ),
        SizedBox(height: 14),
        Row(
          children: [
            Opacity(opacity: .45, child: BrandMark(size: 22)),
            SizedBox(width: 8),
            Text(
              'eLaundry Sewa',
              style: TextStyle(color: Color(0xFFA3ABB6), fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ],
    ),
  );
}

/// The home page's shape in grey while it loads, so it doesn't jump when the content comes.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final onDark = Colors.white.withValues(alpha: .12);
    Widget darkBlock(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: onDark, borderRadius: BorderRadius.circular(8)),
    );
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        Container(
          color: midnight,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              darkBlock(110, 14),
              const SizedBox(height: 16),
              darkBlock(200, 24),
              const SizedBox(height: 10),
              darkBlock(240, 12),
              const SizedBox(height: 22),
              Container(
                height: 52,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Skeleton(height: 148, radius: 20),
              const SizedBox(height: 20),
              const Skeleton(height: 96, radius: 16),
              const SizedBox(height: 24),
              const Skeleton(width: 140, height: 16, radius: 6),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, box) => Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [for (var i = 0; i < 8; i++) Skeleton(width: (box.maxWidth - 36) / 4, height: (box.maxWidth - 36) / 4, radius: 18)],
                ),
              ),
              const SizedBox(height: 28),
              const Center(child: BrandSpinner(size: 40)),
            ],
          ),
        ),
      ],
    );
  }
}
