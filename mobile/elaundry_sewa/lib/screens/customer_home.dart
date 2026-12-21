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
                builder: (context, _) => cart.pieces == 0 ? const SizedBox.shrink() : CartBar(onTap: _openCart),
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
class CartBar extends StatelessWidget {
  const CartBar({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pieces = cart.pieces;
    final shop = cart.catalog?.shop.name;
    return Material(
      color: midnight,
      elevation: 4,
      shadowColor: Colors.black38,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.shopping_basket_rounded, color: midnight, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$pieces ${pieces == 1 ? 'item' : 'items'} · ${rupees(cart.subtotal)}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    if (shop != null)
                      Text(
                        shop,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12.5),
                      ),
                  ],
                ),
              ),
              const Text(
                'View cart',
                style: TextStyle(color: champagne, fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const Icon(Icons.chevron_right_rounded, color: champagne),
            ],
          ),
        ),
      ),
    );
  }
}

class PillNavItem {
  const PillNavItem(this.icon, this.selectedIcon, this.label, {this.badge = 0});
  final IconData icon, selectedIcon;
  final String label;

  /// A count shown on the icon, such as pieces in the cart; none when 0.
  final int badge;
}

/// The tabs as a white pill floating above the bottom of the screen, with the chosen one highlighted.
class PillNavBar extends StatelessWidget {
  const PillNavBar({super.key, required this.items, required this.selected, required this.onSelected, this.background = pageGrey});
  final List<PillNavItem> items;
  final int selected;
  final ValueChanged<int> onSelected;
  final Color background;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: background,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Container(
        height: 64,
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 2),
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: hairline),
          boxShadow: const [BoxShadow(color: Color(0x1F0F1D36), blurRadius: 20, offset: Offset(0, 6))],
        ),
        child: Row(
          children: [
            for (final (i, item) in items.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  label: item.badge > 0 ? '${item.label}, ${item.badge}' : item.label,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelected(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(color: i == selected ? const Color(0xFFF6EEDC) : Colors.transparent, borderRadius: BorderRadius.circular(28)),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Badge(
                            isLabelVisible: item.badge > 0,
                            backgroundColor: deepGold,
                            label: Text('${item.badge}'),
                            child: Icon(i == selected ? item.selectedIcon : item.icon, color: i == selected ? deepGold : muted, size: 24),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.label,
                            style: TextStyle(fontSize: 11.5, color: i == selected ? ink : muted, fontWeight: i == selected ? FontWeight.w800 : FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
