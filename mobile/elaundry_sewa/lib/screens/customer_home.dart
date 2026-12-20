import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'account.dart';
import 'cart.dart';
import 'home.dart';
import 'order_detail.dart';

class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key});

  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  int _tab = 0;
  final _feed = ValueNotifier<HomeFeed?>(null);

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  /// Also called from pages opened on top of this one.
  void _openCart() {
    Navigator.popUntil(context, (route) => route.isFirst);
    setState(() => _tab = 1);
  }

  Future<void> _openOrder(Order order) async {
    setState(() => _tab = 2);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(order: order)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        top: _tab != 0, // the home page colours the area behind the status bar
        child: switch (_tab) {
          0 => HomeTab(feed: _feed, openCart: _openCart, openAccount: () => setState(() => _tab = 3)),
          1 => CartView(onPlaced: _openOrder),
          2 => const _Orders(),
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
