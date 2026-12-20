import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../place.dart';
import '../reminders.dart';
import '../state.dart';
import '../ui.dart';
import 'account.dart';
import 'order_detail.dart';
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
  const HomeTab({super.key, required this.feed, required this.openCart, required this.openAccount});

  /// Kept by the parent, so coming back to this tab shows the last page at once.
  final ValueNotifier<HomeFeed?> feed;
  final VoidCallback openCart, openAccount;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final _tip = _tips[Random().nextInt(_tips.length)];
  Place? _place;
  Address? _address;
  String? _error;
  Set<String> _hidden = {};

  @override
  void initState() {
    super.initState();
    _start();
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
      await reminders.update(feed);
    } on ParallelWaitError catch (e) {
      final (a, b) = e.errors as (AsyncError?, AsyncError?);
      final cause = (a ?? b)?.error;
      if (!mounted) return;
      final message = cause is ApiException ? cause.message : 'Something went wrong. Please try again.';
      widget.feed.value == null ? setState(() => _error = message) : showMessage(context, message);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _load();
  }

  void _openShop(Shop shop) => _open(StoreScreen(shop: shop, openCart: widget.openCart));
  void _search({bool filters = false, String sort = 'top'}) =>
      _open(StoreSearch(openCart: widget.openCart, place: _place, showFilters: filters, filter: StoreFilter(sort: sort)));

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
          return RefreshIndicator(onRefresh: _load, child: _page(feed));
        },
      );

  Widget _page(HomeFeed feed) {
    final notes = [for (final n in feed.notes) if (!_hidden.contains(n.id)) n];
    final festive = feed.banners.where((b) => b.style == 'festive').firstOrNull;
    return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.zero, children: [
      _header(feed, notes, festive),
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
          if (feed.rewardsOn) ..._rewards(feed),
          _banners(feed),
          if (feed.products.isNotEmpty) ...[
            const SectionTitle('Freshen up your wardrobe'),
            _row([for (final p in feed.products) _product(p)]),
            _disclosure,
          ],
          SectionTitle('Nearest laundries', trailing: feed.near.isEmpty ? null : TextButton(onPressed: () => _search(sort: 'near'), child: const Text('See all'))),
          if (feed.near.isNotEmpty)
            for (final s in feed.near.take(3)) ShopTile(s, onTap: () => _openShop(s))
          else if (_place == null) ...[
            const Text('Share your location to see the laundries closest to you.', style: TextStyle(color: muted)),
            const SizedBox(height: 8),
            BusyButton(label: 'Find laundries near me', icon: Icons.near_me_outlined, tonal: true, onPressed: _findNear),
          ] else
            const Text('No laundry has shared its location yet.', style: TextStyle(color: muted)),
          SectionTitle('Popular laundries', trailing: TextButton(onPressed: _search, child: const Text('See all'))),
          if (feed.top.isEmpty) const Text('No laundries are open yet.', style: TextStyle(color: muted)),
          for (final s in feed.top.take(5)) ShopTile(s, onTap: () => _openShop(s)),
          if (feed.apps.isNotEmpty) ...[
            const SectionTitle('Apps we like'),
            for (final a in feed.apps)
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox.square(dimension: 48, child: OfferPicture(a, icon: Icons.apps_rounded))),
                  title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([?a.text, 'Sponsored · ${a.store}'].join('\n')),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                  onTap: () => openOffer(context, a),
                ),
              ),
          ],
        ]),
      ),
    ]);
  }

  Widget _header(HomeFeed feed, List<Note> notes, Offer? festive) {
    final address = _address;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: festive == null ? const [brandTeal, brandBlue] : const [Color(0xFFC2410C), Color(0xFF8E1B5A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 10, 16, 18),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: InkWell(
              onTap: () => _open(const AddressesScreen()),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                      child: Text(
                        address == null ? 'Hello, ${session.account?.firstName ?? ''}' : 'Pickup from ${address.label}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Icon(Icons.expand_more_rounded, color: Colors.white),
                  ]),
                  Text(
                    address == null ? 'Add your address' : '${address.street}, ${address.city}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: '${feed.balance} coins, open rewards',
            excludeSemantics: true,
            child: Material(
              color: brandYellow,
              borderRadius: BorderRadius.circular(24),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => _open(const WalletScreen()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.monetization_on_rounded, size: 20, color: ink),
                    const SizedBox(width: 4),
                    Text('${feed.balance}', style: const TextStyle(color: ink, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'For you',
            color: Colors.white,
            icon: Badge(isLabelVisible: notes.isNotEmpty, label: Text('${notes.length}'), child: const Icon(Icons.notifications_outlined)),
            onPressed: () => _showNotes(notes, feed),
          ),
          IconButton(tooltip: 'Your account', color: Colors.white, icon: const Icon(Icons.account_circle_outlined, size: 28), onPressed: widget.openAccount),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _search,
                child: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Row(children: [
                    Icon(Icons.search_rounded, color: muted),
                    SizedBox(width: 10),
                    Expanded(child: Text('Search laundry, shirt, saree...', overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 16))),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Filters',
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: ink,
              minimumSize: const Size.square(52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _search(filters: true),
          ),
        ]),
        if (festive != null) ...[
          const SizedBox(height: 16),
          InkWell(
            onTap: festive.link == null ? null : () => openOffer(context, festive),
            child: Row(children: [
              festive.picture == null
                  ? const Icon(Icons.celebration_rounded, color: brandYellow, size: 52)
                  : ClipRRect(borderRadius: BorderRadius.circular(16), child: SizedBox.square(dimension: 76, child: OfferPicture(festive))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(festive.title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                  if (festive.text != null) Text(festive.text!, style: const TextStyle(color: Colors.white, fontSize: 15)),
                ]),
              ),
            ]),
          ),
        ],
      ]),
    );
  }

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

  List<Widget> _rewards(HomeFeed feed) {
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
      const SectionTitle('Play and earn'),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          tile(Icons.casino_rounded, brandYellow, 'Spin and win', feed.canSpin ? 'Your free spin is ready' : 'Next spin tomorrow', () => _open(const WalletScreen())),
          const SizedBox(width: 12),
          tile(Icons.smart_display_rounded, const Color(0xFFBFE6EC), 'Watch and earn', feed.adsLeft > 0 ? '+${feed.coinsPerAd} coins, ${feed.adsLeft} left today' : 'No more ads today',
              () => _open(feed.adsLeft > 0 ? const AdScreen() : const WalletScreen())),
        ]),
      ),
      const SizedBox(height: 16),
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

  Widget _product(Offer p) => SizedBox(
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
                  if (p.text != null) Text(p.text!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text('On ${p.store}', overflow: TextOverflow.ellipsis, style: const TextStyle(color: brandBlue, fontSize: 13, fontWeight: FontWeight.w600)),
                ]),
              ),
            ]),
          ),
        ),
      );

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
