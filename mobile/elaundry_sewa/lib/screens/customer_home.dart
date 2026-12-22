import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../activity.dart';
import '../art.dart';
import '../api.dart';
import '../notifications.dart';
import '../push.dart';
import '../models.dart';
import '../prices.dart';
import '../state.dart';
import '../ui.dart';
import 'account.dart';
import 'cart.dart';
import 'deals.dart';
import 'home.dart';
import 'order_detail.dart';
import 'rewards.dart';

class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key});

  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  // The tabs, in order.
  static const _home = 0, _deals = 1, _cart = 2, _orders = 3, _account = 4;

  int _tab = _home;
  final _feed = ValueNotifier<HomeFeed?>(null);
  final _prices = ValueNotifier<PriceList?>(null);
  Activity? _activity;
  CartWatcher? _watcher;
  StreamSubscription<AppNote>? _opens;

  @override
  void initState() {
    super.initState();
    // Order updates and offers: in the notification centre, and on the phone once Firebase is set up.
    notes.start();
    push.start();
    _opens = notes.opens.listen(_openNote);
    Activity.load().then((a) {
      if (!mounted) return;
      setState(() => _activity = a);
      _watcher = CartWatcher(a);
    });
  }

  /// A tapped notification: an order opens its tracking, an offer opens the deals.
  Future<void> _openNote(AppNote n) async {
    if (!mounted) return;
    Navigator.popUntil(context, (route) => route.isFirst);
    if (n.orderId != null && (n.action == 'track' || n.action == 'order')) {
      try {
        final order = await api.order(n.orderId!);
        if (mounted) await _openOrder(order);
      } on ApiException catch (e) {
        if (mounted) showMessage(context, e.message);
      }
    } else if (n.action == 'deals') {
      setState(() => _tab = _deals);
    } else if (n.action == 'coins') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
    }
  }

  @override
  void dispose() {
    _opens?.cancel();
    _watcher?.dispose();
    _feed.dispose();
    _prices.dispose();
    super.dispose();
  }

  /// Also called from pages opened on top of this one.
  void _openCart() {
    Navigator.popUntil(context, (route) => route.isFirst);
    setState(() => _tab = _cart);
  }

  Future<void> _openOrder(Order order) async {
    setState(() => _tab = _orders);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(order: order)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              top: _tab != _home, // the home page colours the area behind the status bar
              child: switch (_tab) {
                _home => HomeTab(
                  feed: _feed,
                  prices: _prices,
                  activity: _activity,
                  openCart: _openCart,
                  openAccount: () => setState(() => _tab = _account),
                  openDeals: () => setState(() => _tab = _deals),
                ),
                _deals => DealsTab(prices: _prices, openCart: _openCart, activity: _activity),
                _cart => CartView(onPlaced: _openOrder),
                _orders => const _Orders(),
                _ => const AccountView(),
              },
            ),
          ),
          // A cart bar floats over Home and Deals once something is in the cart, as in quick-commerce apps.
          if (_tab == _home || _tab == _deals)
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: ListenableBuilder(
                listenable: cart,
                builder: (context, _) => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (child, a) => SlideTransition(position: Tween(begin: const Offset(0, 1.2), end: Offset.zero).animate(a), child: child),
                  child: cart.pieces == 0 ? const SizedBox.shrink() : CartBar(onTap: _openCart),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: cart,
        builder: (context, _) => PillNavBar(
          selected: _tab,
          // Matches the page behind it, so the bar floats.
          background: _tab == _home ? Colors.white : pageGrey,
          onSelected: (i) => setState(() => _tab = i),
          items: [
            const PillNavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
            const PillNavItem(Icons.local_offer_outlined, Icons.local_offer_rounded, 'Deals'),
            PillNavItem(Icons.shopping_basket_outlined, Icons.shopping_basket_rounded, 'Cart', badge: cart.pieces),
            const PillNavItem(Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Orders'),
            const PillNavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Account'),
          ],
        ),
      ),
    );
  }
}

class _Orders extends StatelessWidget {
  const _Orders();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your orders')),
      body: LoadedList<Order>(
        load: api.orders,
        empty: const EmptyNote(icon: Icons.receipt_long_outlined, title: 'No orders yet', detail: 'Your laundry orders will show up here.'),
        itemBuilder: (context, order, reload) => OrderCard(
          order: order,
          subtitle: order.shop,
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(order: order)));
            reload();
          },
        ),
      ),
    );
  }
}

/// What is in the cart and the way to it, in one tap.
/// The live cart pill, as in quick-commerce apps: the clothes' pictures, "View cart" and the count,
/// floating above the menu. It bumps each time something is added or taken out.
class CartBar extends StatefulWidget {
  const CartBar({super.key, required this.onTap, this.cart});
  final VoidCallback onTap;

  /// The cart to show; the customer's own cart when left out.
  final Cart? cart;

  @override
  State<CartBar> createState() => _CartBarState();
}

class _CartBarState extends State<CartBar> with SingleTickerProviderStateMixin {
  late final Cart _cart = widget.cart ?? cart;
  late final _bump = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  late int _pieces = _cart.pieces;

  @override
  void initState() {
    super.initState();
    _cart.addListener(_changed);
  }

  @override
  void dispose() {
    _cart.removeListener(_changed);
    _bump.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {}); // the count and pictures follow the cart, wherever the bar is shown
    if (_cart.pieces == _pieces) return;
    _pieces = _cart.pieces;
    _bump.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final pieces = _cart.pieces;
    // Newest first, as the eye reads the left-most picture first.
    final lines = _cart.lines.values.toList().reversed.take(3).toList();
    const thumb = 40.0, overlap = 14.0;
    return Center(
      child: ScaleTransition(
        scale: TweenSequence([
          TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.06), weight: 1),
          TweenSequenceItem(tween: Tween(begin: 1.06, end: 1.0), weight: 1),
        ]).animate(CurvedAnimation(parent: _bump, curve: Curves.easeOut)),
        child: Semantics(
          button: true,
          label: 'View cart, $pieces ${pieces == 1 ? 'item' : 'items'}, ${rupees(_cart.subtotal)}',
          excludeSemantics: true,
          // The shadow sits outside the Material: inside, it is cut off square at the pill's edges.
          child: DecoratedBox(
            decoration: const ShapeDecoration(
              shape: StadiumBorder(),
              shadows: [BoxShadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 5))],
            ),
            child: Material(
              color: Colors.transparent,
              child: Ink(
                decoration: const ShapeDecoration(
                  shape: StadiumBorder(),
                  gradient: LinearGradient(colors: [Color(0xFF1C3560), midnight]),
                ),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: widget.onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(7, 7, 7, 7),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox(
                        width: thumb + (lines.length - 1) * (thumb - overlap),
                        height: thumb,
                        child: Stack(children: [
                          for (final (i, l) in lines.indexed.toList().reversed)
                            Positioned(
                              left: i * (thumb - overlap),
                              child: Container(
                                width: thumb,
                                height: thumb,
                                decoration: BoxDecoration(color: ivory, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                                child: ClipOval(
                                  child: l.photo != null
                                      ? ItemPicture(item: l.item, photo: l.photo, size: thumb)
                                      : Padding(padding: const EdgeInsets.all(6), child: ArtImage(Art.forItem(l.item.name), size: thumb - 12)),
                                ),
                              ),
                            ),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('View cart', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16.5, height: 1.1)),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(position: Tween(begin: const Offset(0, .5), end: Offset.zero).animate(a), child: child),
                          ),
                          child: Text(
                            '$pieces ${pieces == 1 ? 'item' : 'items'} · ${rupees(_cart.subtotal)}',
                            key: ValueKey(pieces),
                            style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ]),
                      const SizedBox(width: 16),
                      Container(
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(color: champagne, shape: BoxShape.circle),
                        child: const Icon(Icons.chevron_right_rounded, color: midnight, size: 28),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
