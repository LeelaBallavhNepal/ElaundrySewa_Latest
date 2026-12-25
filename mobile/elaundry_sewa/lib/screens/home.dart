import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'package:material_ui/material_ui.dart';

import '../activity.dart';
import '../art.dart';
import '../api.dart';
import '../app_config.dart';
import '../models.dart';
import '../photos.dart';
import '../place.dart';
import '../prices.dart';
import '../reminders.dart';
import '../state.dart';
import '../ui.dart';
import 'account.dart';
import 'deals.dart';
import 'give_back.dart';
import 'refer.dart';
import 'notifications.dart';
import 'order_detail.dart';
import 'premium.dart';
import 'rewards.dart';
import 'shop_picks.dart';
import 'stores.dart';

/// Shown when the admin has no banner of their own.
const _tips = [
  ('Treat stains early', 'Dab, never rub. Add a note about the stain in your cart.'),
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

  /// The floating note bar stays out of the way at the top of the page, where the hero and services are.
  /// It shows once they have scrolled past them, and slides away again while they scroll down.
  final _noteHider = ScrollHider(revealAfter: 360);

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
    _noteHider.dispose();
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
      picks.load().ignore();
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

  /// Adds clothes for the cart's laundry, or else the nearest or best-rated one; with none known, the search picks one.
  Future<void> _scanClothes(HomeFeed feed) async {
    final shop = cart.catalog?.shop ?? [...feed.near, ...feed.top].firstOrNull;
    if (shop == null) {
      showMessage(context, 'Choose a laundry first, then add your clothes.');
      return _search();
    }
    if (!await useShop(context, shop) || !mounted) return;
    final services = cart.catalog?.services ?? const <String>[];
    if (services.isEmpty) return _openShop(shop);
    await scanFor(context, services.first, widget.openCart);
  }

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

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.feed,
    builder: (context, feed, _) {
      if (_error != null && feed == null) {
        return SafeArea(
          child: ErrorNote(message: _error!, onRetry: _load),
        );
      }
      // White status bar icons on the teal, as in the reference.
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: ColoredBox(
          color: pageGrey,
          child: Column(
            children: [
              // The status bar sits on the brand colour, so the header reads as one block.
              Container(
                height: MediaQuery.paddingOf(context).top,
                decoration: const BoxDecoration(gradient: _glow),
              ),
              Expanded(
                child: feed == null
                    ? const HomeSkeleton()
                    : Stack(
                        children: [
                          _noteHider.listen(
                            RefreshIndicator(
                              onRefresh: _load,
                              child: ValueListenableBuilder(valueListenable: widget.prices, builder: (context, prices, _) => _page(feed, prices)),
                            ),
                          ),
                          // The first note floats over the page, like an offer bar, while the cart is empty.
                          // It is hidden at the top and while they scroll down, so it never covers the page (or an ad).
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 10,
                            child: _noteHider.hide(
                              ListenableBuilder(listenable: cart, builder: (context, _) => cart.pieces > 0 ? const SizedBox.shrink() : _noteBar(feed)),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _page(HomeFeed feed, PriceList? prices) {
    final apps = [
      for (final a in feed.apps)
        if (a.style != 'game') a,
    ];
    final activity = widget.activity;
    final services = prices == null ? const <ServicePrice>[] : (activity == null ? prices.services : byUse(prices.services, (s) => s.name, activity));
    const gap = SizedBox(height: 20);
    // The header (logo, where pickups go, search) stays put while the page scrolls under it.
    return Column(
      children: [
        _header(feed),
        Expanded(
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // The teal runs on behind the hero card and fades softly into the page under it, as in the reference.
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (box) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
                          stops: [0, .45, 1],
                        ).createShader(box),
                        child: const DecoratedBox(decoration: BoxDecoration(gradient: _glow)),
                      ),
                    ),
                    Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 18), child: _hero(feed)),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 110),
                sliver: SliverList.list(
                  children: _margins([
                    if (services.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      SectionTitle('Our services', trailing: SeeAll(onTap: _search)),
                      _servicesRow(services),
                    ],
                    if (prices != null && prices.deals.isNotEmpty) ...[
                      gap,
                      SectionTitle('Best prices near you', trailing: SeeAll(onTap: widget.openDeals)),
                      Container(
                        decoration: softCard(radius: 16),
                        child: Column(
                          children: [
                            for (final (i, d) in prices.deals.take(3).indexed) ...[
                              if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14, color: hairline),
                              _dealRow(d, prices),
                            ],
                          ],
                        ),
                      ),
                    ],
                    gap,
                    _scanCard(feed),
                    ListenableBuilder(listenable: cart, builder: (_, _) => _yourLaundry()),
                    if (prices != null && prices.items.isNotEmpty) ...[
                      gap,
                      SectionTitle('Browse by clothes', trailing: SeeAll(onTap: widget.openDeals)),
                      _clothesRow(prices),
                    ],
                    gap,
                    _dealsCard(),
                    if (feed.rewardsOn) ...[gap, ..._rewards(feed)],
                    // More than cleaning: donating old clothes, and what's coming next.
                    gap,
                    GiveBack(feed: feed, startOrder: _startOrder),
                    // Flipkart picks for the clothes they wash, outfit combos, deals and the friends' game.
                    const _FullBleed(child: ShopPicks()),
                    gap,
                    _tipCard(),
                    const HomeAd(),
                    const SizedBox(height: 24),
                    PremiumStrip(onTap: () => _open(const PremiumScreen())),
                    gap,
                    SectionTitle(
                      'Laundries near you',
                      trailing: feed.near.isEmpty ? null : SeeAll(onTap: () => _search(sort: 'near')),
                    ),
                    if (feed.near.isNotEmpty)
                      _row([for (final s in feed.near.take(8)) _shopCard(s)])
                    else if (_place == null) ...[
                      const Text('Share your location to see the laundries closest to you.', style: TextStyle(color: muted)),
                      const SizedBox(height: 12),
                      BusyButton(label: 'Find laundries near me', icon: Icons.near_me_outlined, tonal: true, onPressed: _findNear),
                    ] else
                      const Text('No laundry has shared its location yet.', style: TextStyle(color: muted)),
                    gap,
                    SectionTitle('Top rated', trailing: SeeAll(onTap: _search)),
                    if (feed.top.isEmpty) const Text('No laundries are open yet.', style: TextStyle(color: muted)),
                    for (final (i, s) in feed.top.take(5).indexed) ...[if (i > 0) const Divider(height: 1, color: hairline), _shopRow(s)],
                    if (apps.isNotEmpty) ...[gap, const SectionTitle('Apps we like'), for (final a in apps) _appTile(a)],
                    const _Footer(),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The header's teal, top and bottom: the hero card's backdrop continues the bottom one.
  /// The header's deep blue-teal, lighter in the middle and darker at the sides, as in the reference.
  static const _glow = LinearGradient(
    colors: [Color(0xFF02222C), Color(0xFF063D4D), Color(0xFF0A4759), Color(0xFF063D4D), Color(0xFF02222C)],
    stops: [0, .3, .5, .7, 1],
  );

  /// Book pickup: their laundry's page, the cart when it has clothes, or the laundries nearby.
  void _startOrder() => switch (cart.catalog) {
    null => _search(sort: 'near'),
    final c when cart.pieces == 0 => _openShop(c.shop),
    _ => widget.openCart(),
  };

  /// Gives everything but the full-width rows the page's side margins.
  static List<Widget> _margins(List<Widget> children) => [
    for (final c in children) c is _FullBleed ? c : Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: c),
  ];

  /// The logo with the bell and coins, where pickups go, and the search box.
  Widget _header(HomeFeed feed) {
    final address = _address;
    return Container(
      decoration: const BoxDecoration(gradient: _glow),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BrandBar(
            actions: [
              NotificationBell(light: true, plain: true, onTap: () => _open(const NotificationsScreen())),
              if (feed.rewardsOn) CoinPill(balance: feed.balance, onTap: () => _open(const WalletScreen())),
            ],
          ),
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _open(const AddressesScreen()),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.location_on_rounded, color: brandYellow, size: 19),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: address == null ? 'Add your address' : address.label,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (address != null) TextSpan(text: '  •  ${address.city}'),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _searchBar(),
        ],
      ),
    );
  }

  /// The search box, with the filters at its end.
  Widget _searchBar() {
    final words = _hintWords;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
                onTap: _search,
                child: Row(
                  children: [
                    const SizedBox(width: 14),
                    const Icon(Icons.search_rounded, color: ink, size: 23),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                        child: Text(
                          'Search "${words[_hint % words.length]}", "${words[(_hint + 1) % words.length]}", "${words[(_hint + 2) % words.length]}"',
                          key: ValueKey(_hint % words.length),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Filters',
              onPressed: () => _search(filters: true),
              icon: const Icon(Icons.tune_rounded, color: ink, size: 22),
            ),
          ],
        ),
      ),
    );
  }

  /// The big teal card: the season's banner, or the promise of the service, with a basket of fresh towels.
  Widget _hero(HomeFeed feed) {
    final festive = feed.banners.where((b) => b.style == 'festive').firstOrNull;
    final title = festive?.title ?? 'Fresh clothes,\nright at your\ndoor';
    final text = festive?.text ?? 'Premium laundry & dry cleaning, now effortless.';
    return TealCard(
      padding: EdgeInsets.zero,
      onTap: festive?.link == null ? null : () => openOffer(context, festive!),
      child: LayoutBuilder(
        builder: (context, box) {
          final picture = min(box.maxWidth * .56, 210.0);
          return SizedBox(
            height: 196,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Soft light behind the picture.
                Positioned(
                  right: -60,
                  top: -40,
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [Color(0x552E8A8F), Color(0x002E8A8F)]),
                    ),
                  ),
                ),
                if (festive?.picture != null)
                  Positioned(
                    right: 14,
                    top: 14,
                    bottom: 14,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: AspectRatio(aspectRatio: 1, child: OfferPicture(festive!)),
                    ),
                  )
                else ...[
                  Positioned(right: -10, bottom: -4, child: Photo(Photos.basket, size: picture * .94)),
                  // A gold ribbon sweeping under the basket.
                  const Positioned.fill(
                    child: IgnorePointer(child: CustomPaint(painter: _GoldSwoosh())),
                  ),
                ],
                Positioned(
                  left: 18,
                  top: 16,
                  right: box.maxWidth * .4,
                  bottom: 16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: 'serif', color: Colors.white, fontSize: 23, height: 1.08, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 12, height: 1.3),
                      ),
                      const Spacer(),
                      GoldPillButton(label: 'Book pickup', onTap: _startOrder),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// The services as white tiles, four across: a photo with the name under it.
  Widget _servicesRow(List<ServicePrice> services) => LayoutBuilder(
    builder: (context, box) {
      const gap = 10.0;
      final w = (box.maxWidth - 3 * gap) / 4;
      return SizedBox(
        height: w * 1.28,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: services.length,
          separatorBuilder: (_, _) => const SizedBox(width: gap),
          itemBuilder: (_, i) {
            final s = services[i];
            return Pressable(
              onTap: () => _search(service: s.name),
              child: Container(
                width: w,
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                decoration: creamTile(radius: 14),
                child: Column(
                  children: [
                    Expanded(child: Photo(Photos.forService(s.name), size: w * .78)),
                    const SizedBox(height: 2),
                    Text(
                      s.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, height: 1.15, fontWeight: FontWeight.w600, color: ink),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    },
  );

  /// A best price as a row: the item, its service, the price beside the usual one, and Add.
  Widget _dealRow(Deal d, PriceList prices) {
    void open() {
      final row = prices.items.where((r) => r.name == d.name && r.service == d.service).firstOrNull;
      if (row != null) showPrices(context, row, openCart: widget.openCart, activity: widget.activity);
    }

    return InkWell(
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(width: 56, height: 56, decoration: creamTile(radius: 12), alignment: Alignment.center, child: ItemPhoto(d.name, size: 50)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: ink),
                  ),
                  Text(
                    d.service,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              rupees(d.shop.price),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink),
            ),
            if (d.average > d.shop.price) ...[
              const SizedBox(width: 6),
              Text(
                rupees(d.average.round()),
                style: const TextStyle(color: muted, fontSize: 12.5, decoration: TextDecoration.lineThrough),
              ),
            ],
            const SizedBox(width: 12),
            GoldOutlineButton(label: 'Add', onTap: open),
          ],
        ),
      ),
    );
  }

  /// Clothes as tiles in a row, four on screen: the photo on a white tile and the name under it.
  Widget _clothesRow(PriceList prices) {
    // One tile per photo (so "Coat" and "Coat / Blazer" don't both show a blazer), everyday clothes first,
    // then the rest that have a photo, then those that don't.
    final seen = <String>{};
    final items = [
      for (final r in prices.items)
        if (seen.add(Photos.forItem(r.name) ?? r.name)) r,
    ];
    int rank(PriceRow r) => switch (Photos.forItem(r.name)) {
      null => 1000,
      final p => switch (Photos.everyday.indexOf(p)) {
        -1 => 100,
        final i => i,
      },
    };
    items.sort((a, b) => rank(a) - rank(b));
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 10.0;
        final w = (box.maxWidth - 3 * gap) / 4;
        return SizedBox(
          height: w + 28,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: min(items.length, 12),
            separatorBuilder: (_, _) => const SizedBox(width: gap),
            itemBuilder: (_, i) {
              final r = items[i];
              return Pressable(
                onTap: () => showPrices(context, r, openCart: widget.openCart, activity: widget.activity),
                child: SizedBox(
                  width: w,
                  child: Column(
                    children: [
                      Container(
                        width: w,
                        height: w,
                        decoration: creamTile(radius: 14),
                        alignment: Alignment.center,
                        child: ItemPhoto(r.name, size: w * .86),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        r.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  /// Local deals and offers: a teal card with a gift and coins, opening the deals.
  Widget _dealsCard() => TealCard(
    onTap: widget.openDeals,
    padding: EdgeInsets.zero,
    child: SizedBox(
      height: 132,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(right: -6, bottom: -14, child: Photo(Photos.giftCoins, size: 150)),
          Positioned(
            left: 18,
            top: 16,
            right: 130,
            bottom: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Local deals and offers',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -.3),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Save more on your laundry with nearby offers.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 12.5, height: 1.3),
                ),
                const Spacer(),
                GoldPillButton(label: 'View deals', onTap: widget.openDeals),
              ],
            ),
          ),
        ],
      ),
    ),
  );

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

  /// Scan (or pick), schedule, relax: a cream card with a phone scanning a shirt. It says scan only while the admin
  /// has photo scanning on; otherwise clothes are picked from the price list.
  Widget _scanCard(HomeFeed feed) => ListenableBuilder(
    listenable: appConfig,
    builder: (context, _) => _scanCardBody(feed, scan: appConfig.photoScan),
  );

  Widget _scanCardBody(HomeFeed feed, {required bool scan}) => Pressable(
    onTap: () => _scanClothes(feed),
    child: Container(
      height: 150,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFCF6EA), Color(0xFFF1E3C6)]),
        border: Border.all(color: const Color(0xFFEBDDBF)),
      ),
      child: Stack(
        children: [
          Positioned(right: -8, top: -4, bottom: -8, child: Image.asset(Photos.scanPhone, fit: BoxFit.contain, excludeFromSemantics: true)),
          Positioned(
            left: 18,
            top: 16,
            right: 130,
            bottom: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scan ? 'Scan, schedule,\nrelax' : 'Pick, schedule,\nrelax',
                  maxLines: 2,
                  style: TextStyle(fontSize: 20, height: 1.12, fontWeight: FontWeight.w800, color: ink, letterSpacing: -.4),
                ),
                const SizedBox(height: 4),
                Text(
                  scan ? 'Scan your clothes, get a smart estimate, and book.' : 'Pick your clothes from the price list, see the price, and book.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: muted, fontSize: 12, height: 1.3),
                ),
                const Spacer(),
                Material(
                  color: const Color(0xFFF8EBCB),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: champagne),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _scanClothes(feed),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(scan ? Icons.qr_code_scanner_rounded : Icons.add_rounded, size: 18, color: ink),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              scan ? 'Scan clothes' : 'Add clothes',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w700, color: ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  /// The laundry in use, with its services to add clothes to; nothing until one is chosen.
  Widget _yourLaundry() {
    final catalog = cart.catalog;
    if (catalog == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: softCard(radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _openShop(catalog.shop),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
              child: Row(
                children: [
                  ShopLogo(catalog.shop.logo, size: 42),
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
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: ink),
                        ),
                      ],
                    ),
                  ),
                  SeeAll(onTap: _search, label: 'Change'),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final s in catalog.services) GoldOutlineButton(label: '+ $s', onTap: () => scanFor(context, s, widget.openCart))],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _rewards(HomeFeed feed) => [
    _playBanner(
      picture: const Photo(Photos.wheel, size: 58),
      title: feed.canSpin ? 'Your free spin is ready' : 'Spin and win coins',
      text: feed.canSpin ? 'Spin the wheel and win coins for your next wash.' : 'Your next free spin comes tomorrow.',
      action: 'Spin',
      onTap: () => _open(const WalletScreen()),
    ),
    if (feed.adsLeft > 0) ...[
      const SizedBox(height: 12),
      _playBanner(
        picture: const Photo(Photos.play, size: 58),
        title: 'Watch and earn ${feed.coinsPerAd} coins',
        text: '${feed.adsLeft} left today.',
        action: 'Watch',
        onTap: () => _open(const AdScreen()),
      ),
    ],
    if (feed.referrerCoins > 0) ...[
      const SizedBox(height: 12),
      _playBanner(
        picture: const Photo(Photos.friends, size: 58),
        title: 'Invite friends, get ${feed.referrerCoins} coins',
        text: feed.friendCoins > 0 ? 'They get ${feed.friendCoins} coins too, after their first order.' : 'For each friend, after their first order.',
        action: 'Invite',
        onTap: () => _open(const ReferScreen()),
      ),
    ],
  ];

  /// A laundry tip, different each time the page opens.
  Widget _tipCard() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: const Color(0xFFFFF6E5), borderRadius: BorderRadius.circular(18)),
    child: Row(
      children: [
        const Photo(Photos.washer, size: 54),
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

/// The hero's gold ribbon: a tapered sweep along the bottom that rises to the right edge, under the basket.
class _GoldSwoosh extends CustomPainter {
  const _GoldSwoosh();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final ribbon = Path()
      ..moveTo(w * .36, h + 1)
      ..quadraticBezierTo(w * .80, h - 3, w + 1, h * .74)
      ..lineTo(w + 1, h * .74 + 12)
      ..quadraticBezierTo(w * .82, h + 6, w * .36, h + 1)
      ..close();
    final shader = const LinearGradient(
      colors: [Color(0x00E3AE45), Color(0xFFD9A23C), Color(0xFFF7D78E)],
      stops: [0, .45, 1],
    ).createShader(Rect.fromLTWH(w * .36, h * .74, w * .64, h * .26));
    canvas
      ..drawPath(
        ribbon,
        Paint()
          ..color = const Color(0x66E3AE45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..drawPath(ribbon, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_GoldSwoosh old) => false;
}
