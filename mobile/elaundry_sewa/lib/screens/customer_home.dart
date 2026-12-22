import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../activity.dart';
import '../api.dart';
import '../notifications.dart';
import '../push.dart';
import '../models.dart';
import '../prices.dart';
import '../state.dart';
import '../ui.dart';
import 'account.dart';
import 'cart_bar.dart';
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

  /// The floating cart bar slides away while they scroll down a page, so it never covers what they read.
  final _cartHider = ScrollHider();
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
    _cartHider.dispose();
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
      // White status bar icons on Home's teal header, dark ones on the light tabs.
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: _tab == _home ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              top: _tab != _home, // the home page colours the area behind the status bar
              child: _cartHider.listen(switch (_tab) {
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
              }),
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
                  child: cart.pieces == 0 ? const SizedBox.shrink() : _cartHider.hide(CartBar(onTap: _openCart)),
                ),
              ),
            ),
        ],
      ),
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: cart,
        builder: (context, _) => PillNavBar(
          selected: _tab,
          // Matches the page behind it, so the bar floats.
          background: pageGrey,
          onSelected: (i) => setState(() {
            _tab = i;
            _cartHider.reset();
          }),
          items: [
            const PillNavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
            const PillNavItem(Icons.local_offer_outlined, Icons.local_offer_rounded, 'Deals'),
            PillNavItem(Icons.shopping_cart_outlined, Icons.shopping_cart_rounded, 'Cart', badge: cart.pieces),
            const PillNavItem(Icons.event_note_outlined, Icons.event_note_rounded, 'Orders'),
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
