import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'vendor_wallet.dart';

/// The dark header of the vendor and admin dashboards: midnight into indigo.
const dashTop = Color(0xFF0F1D36), _dashBottom = Color(0xFF1E2A5E);

/// The admin's overview of the whole platform.
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key, required this.openReports, required this.openClients});
  final VoidCallback openReports;
  final void Function({required bool laundries}) openClients;

  @override
  Widget build(BuildContext context) => _Dashboard(
    path: 'admin/dashboard',
    header: (d) => [
      const _Eyebrow('INCOME THIS MONTH', color: champagne),
      const SizedBox(height: 6),
      _Hero(rupees(d['incomeMonth'])),
      const SizedBox(height: 6),
      _GoldLink('From ${rupees(d['salesMonth'])} in sales  ·  View reports', onTap: openReports),
      const SizedBox(height: 26),
      _Figures([
        ('Orders today', '${d['ordersToday']}', null),
        ('Shops open', '${d['openShops']}', () => openClients(laundries: true)),
        ('Laundries', '${d['laundries']}', () => openClients(laundries: true)),
        ('Customers', '${d['customers']}', () => openClients(laundries: false)),
      ]),
    ],
    body: (d) => [
      if (d['waitingLaundries'] > 0) _Notice('${_count(d['waitingLaundries'], 'laundry is', 'laundries are')} waiting for your approval', onTap: () => openClients(laundries: true)),
      const _Eyebrow('OPEN ORDERS'),
      const SizedBox(height: 12),
      _Stepper(d['steps'], unassigned: true),
      const SizedBox(height: 30),
      const _Eyebrow('LATEST ORDERS'),
      const SizedBox(height: 12),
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
    header: (d) => [
      InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: openShop,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: champagne.withValues(alpha: .7))),
              child: ClipOval(child: ShopLogo(d['logo'], size: 38)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d['name'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(color: d['open'] ? const Color(0xFF4ADE80) : const Color(0xFFFBBF24), shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          d['open'] ? 'Open for orders' : "Closed. Customers can't find your shop.",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0x80FFFFFF)),
          ],
        ),
      ),
      const SizedBox(height: 26),
      const _Eyebrow('EARNED TODAY', color: champagne),
      const SizedBox(height: 6),
      _Hero(rupees(d['earnedToday'])),
      const SizedBox(height: 6),
      _GoldLink('${rupees(d['earnedMonth'])} this month'),
      const SizedBox(height: 26),
      _Figures([
        ('New orders', '${d['newOrders']}', openNew),
        ('Due today', '${d['dueToday']}', openJobs),
        ('Pickups today', '${d['pickupsToday']}', openJobs),
      ]),
    ],
    body: (d) => [
      if (d['wallet'] case {'on': true} && final wallet) ...[
        if (wallet['canTakeOrders'] != true) _Notice('Your fee wallet is low. Add money or use coins to get new orders.', onTap: () => openFeeWallet(context)),
        _WalletCard(wallet, onTap: () => openFeeWallet(context)),
        const SizedBox(height: 14),
      ],
      if (d['late'] > 0) _Notice('${_count(d['late'], 'order is', 'orders are')} past the promised time', onTap: openJobs),
      const SizedBox(height: 10),
      _Shortcuts([
        (Icons.add_rounded, 'Walk-in', walkIn),
        (Icons.qr_code_scanner_rounded, 'Find by tag', scanTag),
        (Icons.storefront_outlined, 'My shop', openShop),
        if (d['wallet'] case {'on': true}) (Icons.account_balance_wallet_outlined, 'Fee wallet', () => openFeeWallet(context)),
      ]),
      const SizedBox(height: 30),
      Row(
        children: [
          const Expanded(child: _Eyebrow('MY OPEN JOBS')),
          _GoldLink('See all', onTap: openJobs, dark: true),
        ],
      ),
      const SizedBox(height: 12),
      _Stepper(d['steps'], onTap: openJobs),
    ],
  );
}

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// A dashboard: a dark header with one large figure, then the rest on white.
class _Dashboard extends StatefulWidget {
  const _Dashboard({required this.path, required this.header, required this.body});
  final String path;
  final List<Widget> Function(Json) header, body;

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
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [dashTop, _dashBottom]),
              ),
              child: Stack(
                children: [
                  // A soft gold glow in the corner, the only decoration on the header.
                  Positioned(
                    right: -100,
                    top: 30,
                    child: Container(
                      width: 260,
                      height: 260,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [champagne.withValues(alpha: .22), champagne.withValues(alpha: 0)]),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 8, 22, 48),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.header(_data!)),
                  ),
                ],
              ),
            ),
            // The white page rises over the header with rounded corners.
            Transform.translate(
              offset: const Offset(0, -24),
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 26, 20, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.body(_data!)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small letter-spaced label over a section or a figure.
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text, {this.color = muted});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.6),
  );
}

/// The one large figure in the header.
class _Hero extends StatelessWidget {
  const _Hero(this.value);
  final String value;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      value,
      style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w700, letterSpacing: -1.5, height: 1.05),
    ),
  );
}

/// A quiet gold line of text, tappable when it leads somewhere.
class _GoldLink extends StatelessWidget {
  const _GoldLink(this.text, {this.onTap, this.dark = false});
  final String text;
  final VoidCallback? onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: dark ? deepGold : brandYellow, fontSize: 13, fontWeight: FontWeight.w600);
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
        if (onTap != null) Icon(Icons.chevron_right_rounded, size: 18, color: style.color),
      ],
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: onTap == null ? label : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(8), child: label),
    );
  }
}

/// Secondary figures in one row, divided by thin lines instead of boxes.
class _Figures extends StatelessWidget {
  const _Figures(this.figures);
  final List<(String, String, VoidCallback?)> figures;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 18),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0x26FFFFFF))),
    ),
    child: IntrinsicHeight(
      child: Row(
        children: [
          for (final (i, (label, value, onTap)) in figures.indexed) ...[
            if (i > 0) const VerticalDivider(width: 1, thickness: 1, color: Color(0x26FFFFFF)),
            Expanded(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 14, right: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          value,
                          style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -.3),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(label, maxLines: 1, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// A slim line that needs attention, with a gold mark at the start.
class _Notice extends StatelessWidget {
  const _Notice(this.text, {required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 34,
              decoration: BoxDecoration(color: champagne, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 12),
            const Icon(Icons.info_outline_rounded, size: 20, color: deepGold),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(color: ink, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: muted),
          ],
        ),
      ),
    ),
  );
}

/// The laundry's fee wallet as a soft card.
class _WalletCard extends StatelessWidget {
  const _WalletCard(this.wallet, {required this.onTap});
  final Map wallet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: softCard(),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(color: dashTop, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: const Icon(Icons.account_balance_wallet_outlined, color: champagne, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Eyebrow('FEE WALLET'),
                const SizedBox(height: 2),
                Text(
                  rupees(wallet['balance']),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ink, letterSpacing: -.3),
                ),
              ],
            ),
          ),
          Text(
            wallet['ordersLeft'] == null ? 'Open' : 'Enough for\n${_count(wallet['ordersLeft'], 'order', 'orders')}',
            textAlign: TextAlign.right,
            style: const TextStyle(color: muted, fontSize: 12.5, height: 1.3),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, color: muted),
        ],
      ),
    ),
  );
}

/// Line-icon buttons for the things a laundry does most.
class _Shortcuts extends StatelessWidget {
  const _Shortcuts(this.items);
  final List<(IconData, String, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (icon, label, onTap) in items)
        Expanded(
          child: Pressable(
            onTap: onTap,
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: hairline),
                    boxShadow: const [BoxShadow(color: Color(0x140F1D36), blurRadius: 12, offset: Offset(0, 4))],
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: midnight, size: 24),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

/// Orders by stage as a horizontal stepper with counts, from pickup to delivery.
class _Stepper extends StatelessWidget {
  const _Stepper(this.steps, {this.unassigned = false, this.onTap});
  final Json steps;

  /// Shows orders nobody accepted yet. Left out for a laundry, whose jobs are all accepted.
  final bool unassigned;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final stages = [
      if (unassigned) ('Unassigned', 'placed'),
      ('Pickup', 'pickup'),
      ('Cleaning', 'cleaning'),
      ('Ready', 'ready'),
      ('Delivery', 'delivery'),
    ];
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 20, 8, 18),
        decoration: softCard(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, (label, key)) in stages.indexed)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '${steps[key]}',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: steps[key] == 0 ? const Color(0xFFB8BFCA) : ink, letterSpacing: -.3),
                    ),
                    const SizedBox(height: 10),
                    // The rail: a dot on a thin line that runs through every stage.
                    SizedBox(
                      height: 10,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Container(height: 1.5, color: i == 0 ? Colors.transparent : hairline)),
                              Expanded(child: Container(height: 1.5, color: i == stages.length - 1 ? Colors.transparent : hairline)),
                            ],
                          ),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: steps[key] == 0 ? Colors.white : champagne,
                              border: Border.all(color: steps[key] == 0 ? hairline : deepGold, width: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(fontSize: 12.5, color: steps[key] == 0 ? muted : ink, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
