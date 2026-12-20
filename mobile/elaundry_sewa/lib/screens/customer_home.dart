import 'package:material_ui/material_ui.dart';

import '../activity.dart';
import '../models.dart';
import '../prices.dart';
import '../state.dart';
import '../ui.dart';
import 'account.dart';
import 'cart.dart';
import 'deals.dart';
import 'home.dart';
import 'order_detail.dart';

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

  @override
  void initState() {
    super.initState();
    Activity.load().then((a) {
      if (!mounted) return;
      setState(() => _activity = a);
      _watcher = CartWatcher(a);
    });
  }

  @override
  void dispose() {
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
      body: SafeArea(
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
      bottomNavigationBar: ListenableBuilder(
        listenable: cart,
        builder: (context, _) => NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
            const NavigationDestination(icon: Icon(Icons.local_offer_outlined), selectedIcon: Icon(Icons.local_offer_rounded), label: 'Deals'),
            NavigationDestination(
              icon: Badge(isLabelVisible: cart.pieces > 0, label: Text('${cart.pieces}'), child: const Icon(Icons.shopping_basket_outlined)),
              label: 'Cart',
            ),
            const NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Orders'),
            const NavigationDestination(icon: Icon(Icons.person_outline_rounded), label: 'Account'),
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
