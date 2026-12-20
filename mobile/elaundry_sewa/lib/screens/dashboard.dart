import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'vendor_wallet.dart';

const _amber = Color(0xFFA85B00);

/// The admin's overview of the whole platform.
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key, required this.openReports, required this.openClients});
  final VoidCallback openReports;
  final void Function({required bool laundries}) openClients;

  @override
  Widget build(BuildContext context) => _Dashboard(
        path: 'admin/dashboard',
        builder: (d) => [
          if (d['waitingLaundries'] > 0)
            _Alert('${_count(d['waitingLaundries'], 'laundry is', 'laundries are')} waiting for your approval', onTap: () => openClients(laundries: true)),
          _Tiles([
            _Tile('Your income this month', rupees(d['incomeMonth']), Icons.account_balance_wallet_outlined, openReports),
            _Tile('Sales this month', rupees(d['salesMonth']), Icons.insights_rounded, openReports),
            _Tile('Orders today', '${d['ordersToday']}', Icons.receipt_long_outlined),
            _Tile('Shops open', '${d['openShops']}', Icons.storefront_outlined, () => openClients(laundries: true)),
            _Tile('Laundries', '${d['laundries']}', Icons.local_laundry_service_outlined, () => openClients(laundries: true)),
            _Tile('Customers', '${d['customers']}', Icons.groups_outlined, () => openClients(laundries: false)),
          ]),
          _Steps('Open orders', d['steps'], placed: 'Waiting for a laundry'),
          const SectionTitle('Latest orders'),
          if ((d['recent'] as List).isEmpty) const Text('No orders yet.', style: TextStyle(color: muted)),
          for (final o in d['recent'])
            if (Order.fromJson(o) case final order)
              OrderCard(order: order, subtitle: [?order.customer, ?order.shop].join(' · '), onTap: null),
        ],
      );
}

/// What a laundry needs to do today. Only its own orders.
class LaundryDashboard extends StatelessWidget {
  const LaundryDashboard({super.key, required this.openNew, required this.openJobs, required this.openShop, required this.walkIn, required this.scanTag});
  final VoidCallback openNew, openJobs, openShop, walkIn, scanTag;

  @override
  Widget build(BuildContext context) => _Dashboard(
        path: 'shop/dashboard',
        builder: (d) => [
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              leading: ShopLogo(d['logo'], size: 48),
              title: Text(d['name'], style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(d['open'] ? 'Open for orders' : 'Closed. Customers can\'t find your shop.'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: openShop,
            ),
          ),
          if (d['wallet'] case {'on': true} && final wallet) ...[
            if (wallet['canTakeOrders'] != true)
              _Alert('Your fee wallet is low. Add money or use coins to get new orders.', onTap: () => openFeeWallet(context)),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined, color: brandTeal),
                title: Text('Fee wallet: ${rupees(wallet['balance'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(wallet['ordersLeft'] == null ? 'Tap to see your wallet' : 'Enough for ${_count(wallet['ordersLeft'], 'order', 'orders')}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openFeeWallet(context),
              ),
            ),
          ],
          if (d['late'] > 0) _Alert('${_count(d['late'], 'order is', 'orders are')} past the promised time', onTap: openJobs),
          _Tiles([
            _Tile('New orders', '${d['newOrders']}', Icons.notifications_none_rounded, openNew),
            _Tile('Due today', '${d['dueToday']}', Icons.event_available_outlined, openJobs),
            _Tile('Earned today', rupees(d['earnedToday']), Icons.payments_outlined),
            _Tile('Earned this month', rupees(d['earnedMonth']), Icons.account_balance_wallet_outlined),
          ]),
          Row(children: [
            Expanded(child: FilledButton.icon(onPressed: walkIn, icon: const Icon(Icons.add_rounded), label: const Text('Walk-in order'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(onPressed: scanTag, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('Find by tag'))),
          ]),
          const SizedBox(height: 12),
          _Steps('My open jobs', d['steps'], pickupsToday: d['pickupsToday'], onTap: openJobs),
        ],
      );
}

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

class _Dashboard extends StatefulWidget {
  const _Dashboard({required this.path, required this.builder});
  final String path;
  final List<Widget> Function(Json) builder;

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  Json? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await api.get(widget.path);
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      _data == null ? setState(() => _error = e.message) : showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return ErrorNote(message: _error!, onRetry: _load);
    if (_data == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: widget.builder(_data!),
      ),
    );
  }
}

class _Alert extends StatelessWidget {
  const _Alert(this.text, {required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        color: const Color(0xFFFFF3D6),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: const Icon(Icons.priority_high_rounded, color: _amber),
          title: Text(text, style: const TextStyle(color: ink, fontWeight: FontWeight.w600)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}

class _Tiles extends StatelessWidget {
  const _Tiles(this.tiles);
  final List<_Tile> tiles;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < tiles.length; i += 2)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: tiles[i]),
              const SizedBox(width: 12),
              Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
            ]),
          ),
      ]);
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, this.icon, [this.onTap]);
  final String label, value;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: brandTeal),
              const SizedBox(height: 10),
              FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: ink))),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(color: muted)),
            ]),
          ),
        ),
      );
}

class _Steps extends StatelessWidget {
  const _Steps(this.title, this.steps, {this.placed, this.pickupsToday = 0, this.onTap});
  final String title;
  final Json steps;

  /// Wording for orders nobody accepted yet. Left out for a laundry, whose jobs are all accepted.
  final String? placed;
  final int pickupsToday;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: ink)),
              const SizedBox(height: 8),
              for (final (label, key) in [
                if (placed != null) (placed!, 'placed'),
                (pickupsToday > 0 ? 'To pick up ($pickupsToday by today)' : 'To pick up', 'pickup'),
                ('Being cleaned', 'cleaning'),
                ('Ready', 'ready'),
                ('Out for delivery', 'delivery'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Expanded(child: Text(label, style: const TextStyle(color: ink))),
                    Text('${steps[key]}', style: TextStyle(color: steps[key] == 0 ? muted : ink, fontWeight: FontWeight.w700)),
                  ]),
                ),
            ]),
          ),
        ),
      );
}
