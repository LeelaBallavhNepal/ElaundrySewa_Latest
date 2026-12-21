import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../activity.dart';
import '../art.dart';
import '../api.dart';
import '../models.dart';
import '../place.dart';
import '../prices.dart';
import '../reminders.dart';
import '../state.dart';
import '../ui.dart';
import 'account.dart';
import 'deals.dart';
import 'notifications.dart';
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
    child: ArtImage(switch (n.action) {
      'rate' => Art.star,
      'offer' => Art.tshirt,
      'spin' => Art.die,
      'wallet' => Art.coin,
      'shop' => Art.basket,
      _ => Art.bubbles,
    }, size: 24),
  );

  /// The deep brand colour behind the header, banner and service tiles.
  static const _zoneTop = Color(0xFF1D3A6B), _zone = midnight;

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
            Container(height: MediaQuery.paddingOf(context).top, color: _zoneTop),
            Expanded(
              child: feed == null
                  ? const HomeSkeleton()
                  : Stack(
                      children: [
                        RefreshIndicator(
                          onRefresh: _load,
                          child: ValueListenableBuilder(valueListenable: widget.prices, builder: (context, prices, _) => _page(feed, prices)),
                        ),
                        // The first note floats over the page, like an offer bar, while the cart is empty.
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 10,
                          child: ListenableBuilder(listenable: cart, builder: (context, _) => cart.pieces > 0 ? const SizedBox.shrink() : _noteBar(feed)),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      );
    },
  );

  Widget _page(HomeFeed feed, PriceList? prices) {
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
    final services = prices == null ? const <ServicePrice>[] : (activity == null ? prices.services : byUse(prices.services, (s) => s.name, activity));
    const gap = SizedBox(height: 16);
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: _header(feed)),
        // The search box and service tabs stay at the top while the page scrolls.
        SliverPersistentHeader(
          pinned: true,
          delegate: _PinnedBar(height: services.isEmpty ? 72 : 138, child: _searchBar(feed, services)),
        ),
        // The coloured zone: the season's banner, offers and the service tiles.
        SliverToBoxAdapter(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF16294C), _zone]),
            ),
            padding: const EdgeInsets.only(bottom: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _hero(feed),
                _offers(feed, prices),
                if (services.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), child: _serviceTiles(services)),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: _TabEdge(title: 'Laundry made easy')),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 110),
          sliver: SliverList.list(
            children: _margins([
              _FullBleed(child: _shortcuts(feed)),
              gap,
              ListenableBuilder(listenable: cart, builder: (_, _) => _scanCard()),
              if (prices != null && prices.items.isNotEmpty) ...[gap, SectionTitle('Browse by clothes', trailing: _seeAll(widget.openDeals)), _clothesGrid(prices)],
              if (prices != null && prices.deals.isNotEmpty) ...[
                gap,
                SectionTitle('Best prices near you', trailing: _seeAll(widget.openDeals)),
                _row([
                  for (final d in prices.deals.take(8))
                    DealCard(
                      d,
                      width: 150,
                      onTap: () {
                        final row = prices.items.where((r) => r.name == d.name && r.service == d.service).firstOrNull;
                        if (row != null) showPrices(context, row, openCart: widget.openCart, activity: activity);
                      },
                    ),
                ]),
              ],
              if (feed.rewardsOn) ...[gap, ..._rewards(feed)],
              if (games.isNotEmpty) ...[gap, if (!feed.rewardsOn) const SectionTitle('Games'), ..._games(games)],
              if (suggestions.isNotEmpty) ...[
                gap,
                SectionTitle(activity == null || activity.isEmpty ? 'Care for your clothes' : 'Picked for you'),
                _row([for (final s in suggestions) _product(s)]),
                _disclosure,
              ],
              gap,
              _tipCard(),
              const SizedBox(height: 24),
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
  static List<Widget> _margins(List<Widget> children) => [for (final c in children) c is _FullBleed ? c : Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: c)];

  static Widget _seeAll(VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(foregroundColor: dealGreen, visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6)),
    child: const Text('See all'),
  );

  /// When clothes come back and where they are picked up, then coins and the account, like a quick-commerce header.
  Widget _header(HomeFeed feed) {
    final address = _address;
    final turnaround = cart.catalog?.turnaround;
    return Container(
      color: _zoneTop,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _open(const AddressesScreen()),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    turnaround == null ? 'eLaundry Sewa' : 'Clothes back in',
                    style: const TextStyle(color: ivory, fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: [
                        Text(
                          turnaround == null ? 'Doorstep pickup' : '${turnaround.inHours} hours',
                          style: const TextStyle(color: Colors.white, fontSize: 30, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.8),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: address == null ? 'HELLO, ${(session.account?.firstName ?? '').toUpperCase()}' : address.label.toUpperCase(),
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                              TextSpan(text: address == null ? ' - Add your address' : ' - ${address.street}, ${address.city}'),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down_rounded, color: Colors.white, size: 24),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          NotificationBell(light: true, onTap: () => _open(const NotificationsScreen())),
          const SizedBox(width: 8),
          if (feed.rewardsOn) ...[_coinButton(feed), const SizedBox(width: 8)],
          Semantics(
            button: true,
            label: 'Your account',
            excludeSemantics: true,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: widget.openAccount,
              child: Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(color: ivory, shape: BoxShape.circle),
                child: const Icon(Icons.person_rounded, color: midnight, size: 28),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The coin wallet as a round button with the balance under it.
  Widget _coinButton(HomeFeed feed) => Semantics(
    button: true,
    label: '${feed.balance} coins, open rewards',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: () => _open(const WalletScreen()),
      child: SizedBox(
        width: 50,
        height: 56,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: .25), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: const ArtImage(Art.coin, size: 28),
            ),
            Positioned(
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: midnight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: champagne, width: 1),
                ),
                child: Text(
                  '${feed.balance}',
                  style: const TextStyle(color: ivory, fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// The search box with its offer, and the service tabs under it.
  Widget _searchBar(HomeFeed feed, List<ServicePrice> services) {
    final words = _hintWords;
    final deal = feed.banners.where((b) => b.style == 'deal').firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 52,
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
                      onTap: _search,
                      child: Row(
                        children: [
                          const SizedBox(width: 16),
                          const Icon(Icons.search_rounded, color: ink, size: 24),
                          const SizedBox(width: 12),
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
                        ],
                      ),
                    ),
                  ),
                  if (deal != null) ...[
                    Container(width: 1, height: 26, color: hairline),
                    InkWell(
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(16)),
                      onTap: () => deal.link == null ? widget.openDeals() : openOffer(context, deal),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 124),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const ArtImage(Art.label, size: 28),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  deal.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xFFC0255B), fontWeight: FontWeight.w700, fontSize: 12.5, height: 1.15),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ] else
                    const Padding(
                      padding: EdgeInsets.only(right: 14),
                      child: Icon(Icons.center_focus_strong_outlined, color: muted, size: 22),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (services.isNotEmpty) _serviceTabs(services),
      ],
    );
  }

  /// Services as icon tabs under the search box, with a line under the chosen one.
  Widget _serviceTabs(List<ServicePrice> services) {
    Widget tab(IconData icon, String label, VoidCallback onTap, {bool selected = false}) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Icon(icon, color: Colors.white, size: 26),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: selected ? FontWeight.w800 : FontWeight.w500),
            ),
            const SizedBox(height: 8),
            Container(
              height: 4,
              width: 40,
              decoration: BoxDecoration(
                color: selected ? Colors.white : Colors.transparent,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
              ),
            ),
          ],
        ),
      ),
    );
    return SizedBox(
      height: 66,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        children: [
          tab(Icons.local_mall_rounded, 'All', _search, selected: true),
          for (final s in services) tab(serviceIcon(s.name), s.name, () => _search(service: s.name)),
          tab(Icons.local_offer_outlined, 'Deals', widget.openDeals),
        ],
      ),
    );
  }

  /// The big picture under the header: the season's banner, or the promise of the service, with 3D clothes.
  Widget _hero(HomeFeed feed) {
    final festive = feed.banners.where((b) => b.style == 'festive').firstOrNull;
    final title = festive?.title ?? 'Fresh clothes,\nright at your door';
    final text = festive?.text ?? 'Scan, schedule and relax. We pick up and bring them back.';
    return GestureDetector(
      onTap: festive?.link == null ? null : () => openOffer(context, festive!),
      child: SizedBox(
        height: 178,
        child: Stack(
          children: [
            // Soft light behind the picture.
            Positioned(
              right: -40,
              top: -20,
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [const Color(0xFF3A63A8).withValues(alpha: .55), const Color(0x003A63A8)]),
                ),
              ),
            ),
            if (festive?.picture != null)
              Positioned(
                right: 16,
                top: 14,
                bottom: 14,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(aspectRatio: 1, child: OfferPicture(festive!)),
                ),
              )
            else ...[
              const Positioned(right: 70, top: 22, child: ArtImage(Art.bubbles, size: 56)),
              const Positioned(right: 14, top: 40, child: ArtImage(Art.basket, size: 112)),
              const Positioned(right: 108, bottom: 10, child: ArtImage(Art.tshirt, size: 62)),
              const Positioned(right: 16, top: 12, child: ArtImage(Art.sparkles, size: 34)),
            ],
            Positioned(
              left: 18,
              top: 18,
              right: 170,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (festive != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: champagne, borderRadius: BorderRadius.circular(6)),
                      child: const Text(
                        'THIS SEASON',
                        style: TextStyle(color: midnight, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1),
                      ),
                    ),
                  Text(
                    title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 22, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.5),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12.5, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Short offers as a row of pills on the coloured zone: discounts, specials, free spin, coins to spend.
  Widget _offers(HomeFeed feed, PriceList? prices) {
    final pills = <Widget>[
      for (final d in feed.banners)
        if (d.style == 'deal' || d.style == 'special') _pill(d.style == 'deal' ? Art.label : Art.gift, d.title, () => d.link == null ? widget.openDeals() : openOffer(context, d)),
      if (feed.rewardsOn && feed.canSpin) _pill(Art.die, 'Free spin: win coins', () => _open(const WalletScreen())),
      if (feed.rewardsOn && feed.adsLeft > 0) _pill(Art.tv, 'Watch and earn ${feed.coinsPerAd} coins', () => _open(const AdScreen())),
      if (feed.rewardsOn && feed.balance > 0) _pill(Art.coin, 'Use ${feed.balance} coins at checkout', widget.openCart),
    ];
    if (pills.isEmpty) return const SizedBox.shrink();
    return _row(pills, gap: 10);
  }

  Widget _pill(Art art, String text, VoidCallback onTap) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .22),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: champagne.withValues(alpha: .55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(color: ivory, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: ArtImage(art, size: 20),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, color: Colors.white70, size: 18),
        ],
      ),
    ),
  );

  /// Service tiles, three to a row, the most used first and tall when there are enough to fill two rows beside it.
  Widget _serviceTiles(List<ServicePrice> services) {
    const gap = 10.0, rowGap = 18.0;
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - 2 * gap) / 3;
        final h = w * 1.12;
        Widget tile(ServicePrice s, {bool tall = false}) => SizedBox(
          width: w,
          height: tall ? h * 2 + rowGap : h,
          child: ServiceTile(
            name: s.name,
            from: s.from,
            colour: midnight,
            tall: tall,
            onTap: () => _search(service: s.name),
          ),
        );
        final rows = <Widget>[];
        var rest = services;
        if (services.length >= 5) {
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tile(services[0], tall: true),
                const SizedBox(width: gap),
                Column(
                  children: [
                    Row(
                      children: [
                        tile(services[1]),
                        const SizedBox(width: gap),
                        tile(services[2]),
                      ],
                    ),
                    const SizedBox(height: rowGap),
                    Row(
                      children: [
                        tile(services[3]),
                        const SizedBox(width: gap),
                        tile(services[4]),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          );
          rest = services.sublist(5);
        }
        for (var i = 0; i < rest.length; i += 3) {
          rows.add(
            Row(
              children: [
                for (var j = i; j < i + 3 && j < rest.length; j++) ...[if (j > i) const SizedBox(width: gap), tile(rest[j])],
              ],
            ),
          );
        }
        return Column(
          children: [
            for (final (i, r) in rows.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : rowGap),
                child: r,
              ),
          ],
        );
      },
    );
  }

  /// Round picture shortcuts to the things customers do most.
  Widget _shortcuts(HomeFeed feed) {
    Widget chip(Art art, String label, VoidCallback onTap, {bool first = false}) => Pressable(
      onTap: onTap,
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: first ? const Color(0xFFFFF4DE) : const Color(0xFFF4F6FA),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: first ? champagne : hairline, width: first ? 1.5 : 1),
              ),
              alignment: Alignment.center,
              child: ArtImage(art, size: 40),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(fontSize: 12, height: 1.2, fontWeight: FontWeight.w600, color: ink),
            ),
          ],
        ),
      ),
    );
    return SizedBox(
      height: 104,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          chip(Art.sparkles, 'Top picks', _search, first: true),
          chip(Art.label, 'Best prices', widget.openDeals),
          if (feed.rewardsOn) chip(Art.coin, '${feed.balance} coins', () => _open(const WalletScreen())),
          if (feed.rewardsOn) chip(Art.die, 'Spin and win', () => _open(const WalletScreen())),
          if (feed.rewardsOn && feed.adsLeft > 0) chip(Art.tv, 'Watch and earn', () => _open(const AdScreen())),
          chip(Art.crown, 'Premium', () => _open(const PremiumScreen())),
          chip(Art.pin, 'Near me', () => _place == null ? _findNear() : _search(sort: 'near')),
        ],
      ),
    );
  }

  /// Clothes grouped by kind, each tile with two pictures and how many more items it holds.
  Widget _clothesGrid(PriceList prices) {
    final groups = <String, List<PriceRow>>{};
    for (final r in prices.items) {
      (groups[r.category] ??= []).add(r);
    }
    final entries = groups.entries.take(6).toList();
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - 2 * 10) / 3;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final e in entries)
              SizedBox(
                width: w,
                child: Pressable(
                  onTap: widget.openDeals,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
                    decoration: BoxDecoration(color: const Color(0xFFEAF2F6), borderRadius: BorderRadius.circular(16)),
                    child: Column(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.bottomCenter,
                          children: [
                            Row(
                              children: [
                                for (final (i, r) in e.value.take(2).indexed) ...[
                                  if (i > 0) const SizedBox(width: 4),
                                  Expanded(
                                    child: AspectRatio(
                                      aspectRatio: 1,
                                      child: Container(
                                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                                        alignment: Alignment.center,
                                        child: ArtImage(Art.forItem(r.name), size: w * .3),
                                      ),
                                    ),
                                  ),
                                ],
                                if (e.value.length == 1) const Expanded(child: SizedBox()),
                              ],
                            ),
                            if (e.value.length > 2)
                              Positioned(
                                bottom: -9,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFEAF2F6), width: 2),
                                  ),
                                  child: Text(
                                    '+${e.value.length - 2} more',
                                    style: const TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          e.key,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink, height: 1.2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// The first note, floating near the bottom like an offer bar, with a way to see the rest.
  Widget _noteBar(HomeFeed feed) {
    final notes = [
      for (final n in feed.notes)
        if (!_hidden.contains(n.id)) n,
    ];
    if (notes.isEmpty) return const SizedBox.shrink();
    final n = notes.first;
    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _act(n, feed),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            children: [
              _noteIcon(n),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, color: ink, fontSize: 14.5),
                    ),
                    Text(
                      notes.length > 1 ? '${n.text} · ${notes.length - 1} more' : n.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(64, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  foregroundColor: const Color(0xFFC0255B),
                  side: const BorderSide(color: Color(0xFFC0255B), width: 1.4),
                ),
                onPressed: () => notes.length > 1 ? _showNotes(notes, feed) : _act(n, feed),
                child: Text(notes.length > 1 ? 'See all' : 'View'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _games(List<Offer> games) => [
    for (final g in games)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _playBanner(
          picture: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox.square(dimension: 46, child: OfferPicture(g, icon: Icons.sports_esports_outlined)),
          ),
          title: g.title,
          text: [?g.text, 'Sponsored · ${g.store}'].join('\n'),
          action: 'Play',
          onTap: () => openOffer(context, g),
        ),
      ),
  ];

  /// A dark banner with a picture, two lines and a gold-edged button, as quick-commerce apps show their games.
  Widget _playBanner({required Widget picture, required String title, required String text, required String action, required VoidCallback onTap}) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [Color(0xFF1D4D3C), Color(0xFF0F2F25)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Row(
        children: [
          picture,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: Color(0xFFFFE7A8), fontWeight: FontWeight.w800, fontSize: 15.5),
                ),
                const SizedBox(height: 2),
                Text(text, style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(colors: [Color(0xFFFBE3A6), champagne]),
              border: Border.all(color: const Color(0xFF8A6A2C)),
            ),
            child: Text(
              action,
              style: const TextStyle(color: Color(0xFF5B3D0B), fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );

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
        padding: const EdgeInsets.all(16),
        decoration: softCard(),
        child: Row(
          children: [
            const ArtImage(Art.basket, size: 52),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Scan, schedule, relax',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink),
                  ),
                  SizedBox(height: 2),
                  Text('Choose a laundry, scan your clothes, and we pick them up.', style: TextStyle(color: muted, fontSize: 12.5, height: 1.35)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 42), padding: const EdgeInsets.symmetric(horizontal: 16)),
              onPressed: _search,
              child: const Text('Choose'),
            ),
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

  List<Widget> _rewards(HomeFeed feed) => [
    _playBanner(
      picture: const ArtImage(Art.gift, size: 46),
      title: feed.canSpin ? 'Your free spin is ready' : 'Spin and win coins',
      text: feed.canSpin ? 'Spin the wheel and win coins for your next wash.' : 'Your next free spin comes tomorrow.',
      action: 'Spin',
      onTap: () => _open(const WalletScreen()),
    ),
    if (feed.adsLeft > 0) ...[
      const SizedBox(height: 12),
      _playBanner(
        picture: const ArtImage(Art.tv, size: 46),
        title: 'Watch and earn ${feed.coinsPerAd} coins',
        text: '${feed.adsLeft} left today.',
        action: 'Watch',
        onTap: () => _open(const AdScreen()),
      ),
    ],
  ];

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
                    ? Container(color: const Color(0xFFF4F6FA), alignment: Alignment.center, child: ArtImage(Art.forItem('${p.goesWith ?? ''} ${p.title}'), size: 64))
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
                style: const TextStyle(color: dealGreen, fontSize: 12, fontWeight: FontWeight.w600),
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

  /// A laundry tip, different each time the page opens.
  Widget _tipCard() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: const Color(0xFFFFF6E5), borderRadius: BorderRadius.circular(18)),
    child: Row(
      children: [
        const ArtImage(Art.soap, size: 48),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'TIP OF THE DAY',
                style: TextStyle(color: deepGold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1),
              ),
              const SizedBox(height: 2),
              Text(
                _tip.$1,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink),
              ),
              Text(_tip.$2, style: const TextStyle(color: muted, fontSize: 12.5, height: 1.35)),
            ],
          ),
        ),
      ],
    ),
  );

  static const _disclosure = Padding(
    padding: EdgeInsets.only(top: 10),
    child: Text('Ad. We may earn a commission when you buy through these links.', style: TextStyle(color: muted, fontSize: 11.5)),
  );

  /// Cards in a row that scrolls sideways, edge to edge, with the first card on the page's margin.
  Widget _row(List<Widget> cards, {double gap = 12}) => _FullBleed(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.symmetric(horizontal: 16),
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
      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1D3A6B), Color(0xFF16294C)]),
      boxShadow: [if (overlapsContent || shrinkOffset > 0) BoxShadow(color: Colors.black.withValues(alpha: .2), blurRadius: 8, offset: const Offset(0, 2))],
    ),
    child: child,
  );

  @override
  bool shouldRebuild(_PinnedBar old) => old.height != height || old.child != child;
}

/// Where the coloured zone meets the white page: a raised tab in the middle holding a title.
class _TabEdge extends StatelessWidget {
  const _TabEdge({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 58,
    child: Stack(
      children: [
        Positioned.fill(child: CustomPaint(painter: _TabEdgePainter())),
        Align(
          alignment: const Alignment(0, .15),
          child: Text(
            title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.4, color: ink),
          ),
        ),
      ],
    ),
  );
}

class _TabEdgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = midnight);
    final w = size.width, h = size.height;
    const low = 26.0, r = 22.0;
    final left = w * .16, right = w * .84;
    final path = Path()
      ..moveTo(0, low)
      ..lineTo(left - r, low)
      ..cubicTo(left, low, left - 4, 0, left + r, 0)
      ..lineTo(right - r, 0)
      ..cubicTo(right + 4, 0, right, low, right + r, low)
      ..lineTo(w, low)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
    canvas.drawPath(
      Path()
        ..moveTo(left - r, low)
        ..cubicTo(left, low, left - 4, 0, left + r, 0)
        ..lineTo(right - r, 0)
        ..cubicTo(right + 4, 0, right, low, right + r, low),
      Paint()
        ..color = champagne.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_TabEdgePainter old) => false;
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
