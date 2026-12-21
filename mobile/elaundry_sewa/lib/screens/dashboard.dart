import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../art.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'vendor_wallet.dart';

const _amber = Color(0xFFA85B00);

/// The deep blue of the coloured zone at the top of the dashboards, as on the customer's home page.
const _zoneTop = Color(0xFF1D3A6B), _zoneBottom = Color(0xFF16294C);

/// The admin's overview of the whole platform.
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key, required this.openReports, required this.openClients});
  final VoidCallback openReports;
  final void Function({required bool laundries}) openClients;

  @override
  Widget build(BuildContext context) => _Dashboard(
    path: 'admin/dashboard',
    zone: (d) => [
      const Text(
        'eLaundry Sewa admin',
        style: TextStyle(color: champagne, fontSize: 13, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      const Text('Your income this month', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 14)),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          rupees(d['incomeMonth']),
          style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1),
        ),
      ),
      const SizedBox(height: 16),
      _Tiles([
        _Tile('Sales this month', rupees(d['salesMonth']), Art.growth, openReports),
        _Tile('Orders today', '${d['ordersToday']}', Art.receipt),
        _Tile('Shops open', '${d['openShops']}', Art.store, () => openClients(laundries: true)),
        _Tile('Laundries', '${d['laundries']}', Art.basket, () => openClients(laundries: true)),
        _Tile('Customers', '${d['customers']}', Art.people, () => openClients(laundries: false)),
        _Tile('Reports', 'Open', Art.chart, openReports),
      ], perRow: 3),
    ],
    body: (d) => [
      if (d['waitingLaundries'] > 0) _Alert('${_count(d['waitingLaundries'], 'laundry is', 'laundries are')} waiting for your approval', onTap: () => openClients(laundries: true)),
      _Steps('Open orders', d['steps'], placed: 'Waiting for a laundry'),
      const SectionTitle('Latest orders'),
      if ((d['recent'] as List).isEmpty) const Text('No orders yet.', style: TextStyle(color: muted)),
      for (final o in d['recent'])
        if (Order.fromJson(o) case final order) OrderCard(order: order, subtitle: [?order.customer, ?order.shop].join(' · '), onTap: null),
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
    zone: (d) => [
      InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: openShop,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(16)),
              child: ShopLogo(d['logo'], size: 50),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d['name'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -.4),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: d['open'] ? const Color(0xFF3DDC84) : const Color(0xFFFFB74D), shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(d['open'] ? 'Open for orders' : "Closed. Customers can't find your shop.", style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 13)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white70),
          ],
        ),
      ),
      const SizedBox(height: 18),
      _Tiles([
        _Tile('New orders', '${d['newOrders']}', Art.bell, openNew),
        _Tile('Due today', '${d['dueToday']}', Art.calendar, openJobs),
        _Tile('Earned today', rupees(d['earnedToday']), Art.moneyBag),
        _Tile('Earned this month', rupees(d['earnedMonth']), Art.growth),
      ]),
    ],
    body: (d) => [
      if (d['wallet'] case {'on': true} && final wallet) ...[
        if (wallet['canTakeOrders'] != true) _Alert('Your fee wallet is low. Add money or use coins to get new orders.', onTap: () => openFeeWallet(context)),
        Pressable(
          onTap: () => openFeeWallet(context),
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: softCard(),
            child: Row(
              children: [
                const ArtImage(Art.coin, size: 44),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'FEE WALLET',
                        style: TextStyle(color: deepGold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1),
                      ),
                      Text(
                        rupees(wallet['balance']),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink),
                      ),
                      Text(
                        wallet['ordersLeft'] == null ? 'Tap to see your wallet' : 'Enough for ${_count(wallet['ordersLeft'], 'order', 'orders')}',
                        style: const TextStyle(color: muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: muted),
              ],
            ),
          ),
        ),
      ],
      if (d['late'] > 0) _Alert('${_count(d['late'], 'order is', 'orders are')} past the promised time', onTap: openJobs),
      _Shortcuts([
        (Art.basket, 'Walk-in order', walkIn),
        (Art.label, 'Find by tag', scanTag),
        (Art.store, 'My shop', openShop),
        if (d['wallet'] case {'on': true}) (Art.coin, 'Fee wallet', () => openFeeWallet(context)),
      ]),
      const SizedBox(height: 18),
      _Steps('My open jobs', d['steps'], pickupsToday: d['pickupsToday'], onTap: openJobs),
    ],
  );
}

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// A dashboard: a coloured zone at the top with the headline numbers, then the rest on white.
class _Dashboard extends StatefulWidget {
  const _Dashboard({required this.path, required this.zone, required this.body});
  final String path;
  final List<Widget> Function(Json) zone, body;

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
    if (_data == null) return const Center(child: BrandSpinner(size: 52));
    return ColoredBox(
      color: Colors.white,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_zoneTop, _zoneBottom]),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 34),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.zone(_data!)),
            ),
            // The white page rises over the zone with rounded corners.
            Transform.translate(
              offset: const Offset(0, -20),
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.body(_data!)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Alert extends StatelessWidget {
  const _Alert(this.text, {required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4DC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF3D48F)),
      ),
      child: Row(
        children: [
          const ArtImage(Art.bell, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: ink, fontWeight: FontWeight.w700),
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: _amber),
        ],
      ),
    ),
  );
}

/// Headline numbers as glassy tiles on the coloured zone, two or three to a row.
class _Tiles extends StatelessWidget {
  const _Tiles(this.tiles, {this.perRow = 2});
  final List<_Tile> tiles;
  final int perRow;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < tiles.length; i += perRow)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
          // A fixed height keeps the rows even, whatever the numbers.
          child: SizedBox(
            height: perRow == 2 ? 96 : 104,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = i; j < i + perRow; j++) ...[if (j > i) const SizedBox(width: 10), Expanded(child: j < tiles.length ? tiles[j] : const SizedBox())],
              ],
            ),
          ),
        ),
    ],
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, this.art, [this.onTap]);
  final String label, value;
  final Art art;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: .14), Colors.white.withValues(alpha: .06)]),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -.5),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ArtImage(art, size: 32),
            ],
          ),
          const Spacer(),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12.5, height: 1.2),
          ),
        ],
      ),
    ),
  );
}

/// Picture buttons for the things a laundry does most.
class _Shortcuts extends StatelessWidget {
  const _Shortcuts(this.items);
  final List<(Art, String, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (art, label, onTap) in items)
        Expanded(
          child: Pressable(
            onTap: onTap,
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F6FA),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: hairline),
                  ),
                  alignment: Alignment.center,
                  child: ArtImage(art, size: 38),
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
        ),
    ],
  );
}

/// Orders by stage as a row of pictures with counts, from pickup to delivery.
class _Steps extends StatelessWidget {
  const _Steps(this.title, this.steps, {this.placed, this.pickupsToday = 0, this.onTap});
  final String title;
  final Json steps;

  /// Wording for orders nobody accepted yet. Left out for a laundry, whose jobs are all accepted.
  final String? placed;
  final int pickupsToday;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final stages = [
      if (placed != null) (placed!, 'placed', Art.hourglass),
      (pickupsToday > 0 ? 'To pick up ($pickupsToday by today)' : 'To pick up', 'pickup', Art.truck),
      ('Being cleaned', 'cleaning', Art.bubbles),
      ('Ready', 'ready', Art.check),
      ('Out for delivery', 'delivery', Art.package),
    ];
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
        decoration: softCard(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: ink),
                  ),
                ),
                if (onTap != null) const Icon(Icons.chevron_right_rounded, color: muted),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, (label, key, art)) in stages.indexed) ...[
                  Expanded(
                    child: Column(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(color: steps[key] == 0 ? const Color(0xFFF4F6FA) : ivory, shape: BoxShape.circle),
                              alignment: Alignment.center,
                              child: Opacity(opacity: steps[key] == 0 ? .45 : 1, child: ArtImage(art, size: 30)),
                            ),
                            Positioned(
                              right: -6,
                              top: -4,
                              child: Container(
                                constraints: const BoxConstraints(minWidth: 22),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: steps[key] == 0 ? const Color(0xFFC5CBD4) : midnight,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                                child: Text(
                                  '${steps[key]}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11.5, height: 1.2, color: steps[key] == 0 ? muted : ink, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  if (i < stages.length - 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 25),
                      child: SizedBox(width: 8, child: Divider(thickness: 1.5, color: hairline)),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
