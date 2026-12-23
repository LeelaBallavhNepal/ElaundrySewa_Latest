import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../photos.dart';
import '../state.dart';
import '../ui.dart';
import 'admin_wallet.dart';
import 'app_settings_admin.dart';
import 'donations_admin.dart';
import 'friend_games.dart';
import 'offers_admin.dart';
import 'picks_admin.dart';
import 'problems.dart';
import 'referrals_admin.dart';
import 'rewards.dart';
import 'shop_picks.dart';
import 'vendor_wallet.dart';

/// The dark header of the partner and admin Home: it carries on from the app bar's navy into deep teal.
const dashTop = Color(0xFF0D2C44), _dashBottom = Color(0xFF0E5560);

/// "Good morning, Asha": the first line of both Home pages.
String greeting() {
  final h = DateTime.now().hour;
  final part = h < 12
      ? 'Good morning'
      : h < 17
      ? 'Good afternoon'
      : 'Good evening';
  final name = session.account?.firstName ?? '';
  return name.isEmpty ? part : '$part, $name';
}

/// The admin's Home: what needs them, the money, the tools, and the whole platform's orders.
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key, required this.openReports, required this.openClients});
  final VoidCallback openReports;
  final void Function({required bool laundries}) openClients;

  @override
  Widget build(BuildContext context) {
    Future<void> open(Widget screen, VoidCallback reload) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
      reload();
    }

    return _Dashboard(
      path: 'admin/dashboard',
      header: (d, _) => [
        Text(
          greeting(),
          style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 20),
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
      body: (d, reload) {
        final w = d['withdrawals'] ?? const {'count': 0, 'amount': 0};
        final todo = [
          if (d['waitingLaundries'] > 0)
            _Todo(
              Icons.storefront_outlined,
              '${_count(d['waitingLaundries'], 'laundry is', 'laundries are')} waiting for approval',
              () => openClients(laundries: true),
            ),
          if (w['count'] > 0)
            _Todo(
              Icons.account_balance_outlined,
              '${_count(w['count'], 'withdrawal', 'withdrawals')} to pay · ${rupees(w['amount'])}',
              () => open(const WalletAdminScreen(withdrawals: true), reload),
            ),
          if ((d['openProblems'] ?? 0) > 0)
            _Todo(
              Icons.report_problem_outlined,
              '${_count(d['openProblems'], 'problem report', 'problem reports')} to answer',
              () => open(const ProblemsListScreen(base: 'admin/problems'), reload),
            ),
          if ((d['failedTransfers'] ?? 0) > 0)
            _Todo(
              Icons.sync_problem_rounded,
              '${_count(d['failedTransfers'], 'Route payout', 'Route payouts')} failed',
              () => open(const WalletAdminScreen(), reload),
            ),
        ];
        return [
          const _Eyebrow('NEEDS YOU'),
          const SizedBox(height: 10),
          if (todo.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF1B7F4B)),
                  SizedBox(width: 10),
                  Text(
                    'All caught up',
                    style: TextStyle(color: ink, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            )
          else
            Container(
              decoration: softCard(),
              child: Column(
                children: [
                  for (final (i, t) in todo.indexed) ...[if (i > 0) const Divider(height: 1, indent: 56, color: hairline), t],
                ],
              ),
            ),
          const SizedBox(height: 18),
          GlassPanel(
            child: Row(
              children: [
                _Money('Platform fees', rupees(d['feesMonth'] ?? 0), 'this month'),
                Container(width: 1, height: 40, color: const Color(0x26FFFFFF)),
                _Money('Laundry wallets', rupees(d['walletsHeld'] ?? 0), 'held for laundries'),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const _Eyebrow('TOOLS'),
          const SizedBox(height: 12),
          _ToolGrid([
            (Icons.account_balance_wallet_outlined, 'Wallets', () => open(WalletAdminScreen(withdrawals: w['count'] > 0), reload)),
            (Icons.campaign_outlined, 'Offers and ads', () => open(const OffersAdminScreen(), reload)),
            (Icons.shopping_bag_outlined, 'Shopping picks', () => open(const PicksAdminScreen(), reload)),
            (Icons.volunteer_activism_outlined, 'Donations', () => open(const DonationsAdminScreen(), reload)),
            (Icons.group_add_outlined, 'Referrals', () => open(const ReferralsAdminScreen(), reload)),
            (Icons.report_problem_outlined, 'Problems', () => open(const ProblemsListScreen(base: 'admin/problems'), reload)),
            (Icons.support_agent_outlined, 'Support and ads', () => open(const AppSettingsAdminScreen(), reload)),
            (Icons.record_voice_over_outlined, 'Sign-up sources', () => open(const HeardFromScreen(), reload)),
          ]),
          const SizedBox(height: 28),
          const _Eyebrow('OPEN ORDERS'),
          const SizedBox(height: 12),
          _Stepper(d['steps'], unassigned: true),
          const SizedBox(height: 30),
          const _Eyebrow('LATEST ORDERS'),
          const SizedBox(height: 12),
          if ((d['recent'] as List).isEmpty) const Text('No orders yet.', style: TextStyle(color: muted)),
          for (final o in d['recent'])
            if (Order.fromJson(o) case final order) OrderCard(order: order, subtitle: [?order.customer, ?order.shop].join(' · '), onTap: null),
        ];
      },
    );
  }
}

/// The laundry's Home: today's work and money, the wallet, ways to earn coins, and more than laundry.
class LaundryDashboard extends StatelessWidget {
  const LaundryDashboard({super.key, required this.openNew, required this.openJobs, required this.openShop, required this.walkIn, required this.scanTag});
  final VoidCallback openNew, openJobs, openShop, walkIn, scanTag;

  @override
  Widget build(BuildContext context) {
    Future<void> open(Widget screen, VoidCallback reload) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
      reload();
    }

    Future<void> spin(VoidCallback reload) async {
      try {
        final w = await api.wallet();
        if (context.mounted) await open(SpinScreen(w.wheel), reload);
      } on ApiException catch (e) {
        if (context.mounted) showMessage(context, e.message);
      }
    }

    return _Dashboard(
      path: 'shop/dashboard',
      header: (d, reload) => [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hello, ${d['name']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -.2),
                  ),
                  if ((d['area'] as String?)?.isNotEmpty ?? false)
                    InkWell(
                      onTap: openShop,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              d['area'],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13),
                            ),
                          ),
                          const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xCCFFFFFF), size: 18),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _OpenSwitch(open: d['open'], onChanged: reload),
          ],
        ),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The shop's own picture.
              SizedBox(
                width: 104,
                child: Pressable(
                  onTap: openShop,
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: const Color(0xFFFBF1DD),
                      border: Border.all(color: champagne.withValues(alpha: .55)),
                    ),
                    child: d['logo'] == null
                        ? const Center(child: Photo(Photos.storefront, size: 96))
                        : FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: ShopLogo(d['logo'], size: 104)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  children: [
                    _EarnedCard(today: rupees(d['earnedToday']), month: rupees(d['earnedMonth'])),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _Kpi(Icons.assignment_outlined, 'New orders', d['newOrders'], openNew),
                        const SizedBox(width: 6),
                        _Kpi(Icons.event_outlined, 'Due today', d['dueToday'], openJobs),
                        const SizedBox(width: 6),
                        _Kpi(Icons.local_shipping_outlined, 'Pickup today', d['pickupsToday'], openJobs),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      body: (d, reload) {
        final wallet = d['wallet'] as Map;
        final rewards = d['rewards'] as Map?;
        final asked = {...(d['asked'] as List? ?? const []).cast<String>()};
        final steps = d['steps'] as Map;
        return [
          if (d['lateOrder'] case final Map late)
            _Alert(
              title: d['late'] > 1 ? '${d['late']} orders overdue!' : 'Overdue order!',
              text:
                  'Order #${late['number']} is ${late['hours'] >= 48 ? _count(late['hours'] ~/ 24, 'day', 'days') : _count(late['hours'], 'hour', 'hours')} overdue.',
              onTap: openJobs,
            ),
          if (wallet['on'] == true && wallet['canTakeOrders'] != true)
            _Notice('Your wallet is low. Add money or use coins to get new orders.', onTap: () => open(const FeeWalletScreen(), reload)),
          if (!(d['open'] as bool)) _Notice("Your shop is closed, so customers can't find it.", onTap: openShop),
          _SectionHead('Job pipeline (in progress)', action: 'See all', onTap: openJobs),
          Row(
            children: [
              for (final (i, (stage, key)) in [
                (JobStage.pickup, 'pickup'),
                (JobStage.cleaning, 'cleaning'),
                (JobStage.ready, 'ready'),
                (JobStage.delivery, 'delivery'),
              ].indexed) ...[
                if (i > 0) const Icon(Icons.keyboard_double_arrow_right_rounded, size: 16, color: Color(0xFFC9A55E)),
                _PipeStep(stage, steps[key] ?? 0, onTap: openJobs),
              ],
            ],
          ),
          const SizedBox(height: 20),
          const _SectionHead('Quick actions'),
          _Shortcuts([
            (Icons.person_add_alt_1_outlined, 'Walk-in', walkIn),
            (Icons.qr_code_scanner_rounded, 'Scan tag', scanTag),
            (Icons.storefront_outlined, 'My shop', openShop),
            (Icons.account_balance_wallet_outlined, 'Withdraw', () => open(const FeeWalletScreen(), reload)),
          ]),
          const SizedBox(height: 14),
          _HomeWallet(wallet, onTap: () => open(const FeeWalletScreen(), reload)),
          const SizedBox(height: 22),
          const _SectionHead('Jobs overview'),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: glassCard(radius: 18),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  _Overview(Icons.assignment_outlined, '${steps['pickup'] + steps['cleaning'] + steps['ready'] + steps['delivery']}', 'Open jobs'),
                  const VerticalDivider(width: 1, color: hairline),
                  _Overview(Icons.local_laundry_service_outlined, '${steps['cleaning']}', 'In cleaning'),
                  const VerticalDivider(width: 1, color: hairline),
                  _Overview(Icons.inventory_2_outlined, '${steps['ready']}', 'Ready'),
                  const VerticalDivider(width: 1, color: hairline),
                  _Overview(Icons.task_alt_rounded, '${d['finishedToday'] ?? 0}', 'Finished today'),
                ],
              ),
            ),
          ),
          // Promotions come after the work.
          if (rewards != null) ...[
            const SizedBox(height: 22),
            _SectionHead('Play and earn', action: '${rewards['balance']} coins', onTap: () => open(const FeeWalletScreen(), reload)),
            MenuCard(
              children: [
                MenuRow(
                  photo: Photos.wheel,
                  title: 'Spin the wheel',
                  subtitle: rewards['canSpin'] == true ? 'Your free spin is ready' : 'Back tomorrow for the next spin',
                  onTap: rewards['canSpin'] == true ? () => spin(reload) : null,
                ),
                MenuRow(
                  photo: Photos.play,
                  title: 'Watch an ad',
                  subtitle: (rewards['adsLeft'] ?? 0) > 0 ? '+${rewards['coinsPerAd']} coins · ${rewards['adsLeft']} left today' : 'No more ads today',
                  onTap: (rewards['adsLeft'] ?? 0) > 0 ? () => open(const AdScreen(), reload) : null,
                ),
                MenuRow(
                  photo: Photos.coins,
                  title: 'Use coins for fees',
                  subtitle: 'Coins pay platform fees, so more of each order is yours',
                  onTap: () => open(const FeeWalletScreen(), reload),
                ),
              ],
            ),
          ],
          const _GamesBanner(),
          const _DealsSection(),
          const SizedBox(height: 22),
          const _SectionHead('Growth services'),
          for (final f in d['comingSoon'] ?? const []) _ComingSoonRow(id: f['id'], name: f['name'], asked: asked.contains(f['id']), onAsked: reload),
          const SizedBox(height: 8),
        ];
      },
    );
  }
}

/// Open or closed for orders, switched from Home. The shop's other details are sent back as they are.
class _OpenSwitch extends StatefulWidget {
  const _OpenSwitch({required this.open, required this.onChanged});
  final bool open;
  final VoidCallback onChanged;

  @override
  State<_OpenSwitch> createState() => _OpenSwitchState();
}

class _OpenSwitchState extends State<_OpenSwitch> {
  late bool _open = widget.open;
  bool _busy = false;

  Future<void> _set(bool open) async {
    setState(() {
      _busy = true;
      _open = open;
    });
    try {
      final shop = MyShop.fromJson(await api.get('shop'));
      await api.post('shop', shop.details(open: open));
      widget.onChanged();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _open = !open);
        showMessage(context, e.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: _open,
    label: 'Shop open for orders',
    child: Container(
      padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: _open ? goldGradient : null,
        color: _open ? null : Colors.white.withValues(alpha: .12),
        border: Border.all(color: _open ? Colors.transparent : Colors.white.withValues(alpha: .3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _open ? 'Open shop' : 'Closed',
            style: TextStyle(color: _open ? navy : Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
          ),
          Transform.scale(
            scale: .78,
            child: Switch(value: _open, activeThumbColor: Colors.white, activeTrackColor: const Color(0xFF16A34A), onChanged: _busy ? null : _set),
          ),
        ],
      ),
    ),
  );
}

/// Today's earnings in gold, with the month underneath and a pile of coins.
class _EarnedCard extends StatelessWidget {
  const _EarnedCard({required this.today, required this.month});
  final String today, month;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      color: Colors.white.withValues(alpha: .08),
      border: Border.all(color: champagne.withValues(alpha: .45)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Today's earned",
                style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  today,
                  style: const TextStyle(color: brandYellow, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.6, height: 1.15),
                ),
              ),
              Text(
                '$month this month',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 11.5),
              ),
            ],
          ),
        ),
        const Photo(Photos.coins, size: 58),
      ],
    ),
  );
}

/// A count in the header: new orders, due today, pickups today.
class _Kpi extends StatelessWidget {
  const _Kpi(this.icon, this.label, this.value, this.onTap);
  final IconData icon;
  final String label;
  final int value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: Colors.white.withValues(alpha: .08),
            border: Border.all(color: Colors.white.withValues(alpha: .22)),
          ),
          child: Column(
            children: [
              Icon(icon, color: brandYellow, size: 17),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 11)),
              ),
              Text(
                '$value',
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, height: 1.15),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A red alert at the top of the page, for what is already late.
class _Alert extends StatelessWidget {
  const _Alert({required this.title, required this.text, required this.onTap});
  final String title, text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF1EC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF7C9BC)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: Color(0xFFDC2626), shape: BoxShape.circle),
              child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(color: Color(0xFFB42318), fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  Text(text, style: const TextStyle(color: ink, fontSize: 13)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFFB42318)),
          ],
        ),
      ),
    ),
  );
}

/// A section title with an optional link on the right.
class _SectionHead extends StatelessWidget {
  const _SectionHead(this.title, {this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(color: ink, fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        if (action != null) _GoldLink(action!, onTap: onTap, dark: true),
      ],
    ),
  );
}

/// One stage of the pipeline: its icon in the stage's colour, the count and the name.
class _PipeStep extends StatelessWidget {
  const _PipeStep(this.stage, this.count, {required this.onTap});
  final JobStage stage;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      label: '${stage.short}: $count',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFFBF2), Color(0xFFFBF1DD)]),
            border: Border.all(color: const Color(0xFFEBD9B4)),
          ),
          child: Column(
            children: [
              Icon(stage.icon, color: stage.colour, size: 24),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  stage.short,
                  maxLines: 1,
                  style: const TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '$count',
                style: TextStyle(color: count == 0 ? muted : ink, fontSize: 20, fontWeight: FontWeight.w800, height: 1.2),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A figure in the jobs overview.
class _Overview extends StatelessWidget {
  const _Overview(this.icon, this.value, this.label);
  final IconData icon;
  final String value, label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Icon(icon, color: deepGold, size: 22),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(color: ink, fontSize: 19, fontWeight: FontWeight.w800),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label, maxLines: 1, style: const TextStyle(color: muted, fontSize: 11.5)),
        ),
      ],
    ),
  );
}

/// One thing waiting on the admin, as a row with an icon.
class _Todo extends StatelessWidget {
  const _Todo(this.icon, this.text, this.onTap);
  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: CircleAvatar(
      backgroundColor: const Color(0xFFFFF3D6),
      child: Icon(icon, color: deepGold, size: 20),
    ),
    title: Text(
      text,
      style: const TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 14),
    ),
    trailing: const Icon(Icons.chevron_right_rounded, color: muted),
  );
}

/// Navy glass: a gradient card with a light rim, for money on the white page.
class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final panel = Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A6B72), Color(0xFF0F4E55), midnight]),
        border: Border.all(color: const Color(0x40FFFFFF)),
        boxShadow: const [BoxShadow(color: Color(0x330B3C42), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: child,
    );
    return onTap == null ? panel : Pressable(onTap: onTap, child: panel);
  }
}

/// A figure on a glass panel.
class _Money extends StatelessWidget {
  const _Money(this.label, this.value, this.note);
  final String label, value, note;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(color: brandYellow, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1.2),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
            ),
          ),
          Text(note, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 11.5)),
        ],
      ),
    ),
  );
}

/// The laundry's wallet on Home: balance, what the fee leaves, and any withdrawal on its way.
class _HomeWallet extends StatelessWidget {
  const _HomeWallet(this.wallet, {required this.onTap});
  final Map wallet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = wallet['on'] == true;
    final withdrawing = wallet['withdrawing'];
    final line = withdrawing != null && withdrawing > 0
        ? '${rupees(withdrawing)} withdrawal on its way'
        : wallet['hasPayout'] != true
        ? 'Add your UPI or bank to withdraw'
        : !on
        ? 'Platform fee is not charged yet'
        : wallet['ordersLeft'] == null
        ? 'Fees covered'
        : 'Fees covered for ${_count(wallet['ordersLeft'], 'order', 'orders')}';
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        decoration: glassCard(radius: 18),
        child: Row(
          children: [
            const Photo(Photos.wallet, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Wallet balance',
                    style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    rupees(wallet['balance']),
                    style: const TextStyle(color: ink, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -.3),
                  ),
                  Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: ink),
          ],
        ),
      ),
    );
  }
}

/// Friends' games, one a day, as on the customer's home.
class _GamesBanner extends StatelessWidget {
  const _GamesBanner();

  @override
  Widget build(BuildContext context) {
    if (picks.value == null) picks.load();
    return ValueListenableBuilder(
      valueListenable: picks,
      builder: (context, feed, _) {
        final games = [
          for (final g in feed?.games ?? const <FriendGame>[])
            if (g.link != null) g,
        ];
        if (games.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: HomeGameBanner(games: games),
        );
      },
    );
  }
}

/// Shopping deals from our partners, when there are some.
class _DealsSection extends StatelessWidget {
  const _DealsSection();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: picks,
    builder: (context, feed, _) {
      if (feed == null || feed.deals.isEmpty) return const SizedBox.shrink();
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [SizedBox(height: 26), _Eyebrow('DEALS FOR YOU'), SizedBox(height: 12), DealsRow()],
      );
    },
  );
}

/// A tool on the way. The laundry taps to hear when it opens.
class _ComingSoonRow extends StatelessWidget {
  const _ComingSoonRow({required this.id, required this.name, required this.asked, required this.onAsked});
  final String id, name;
  final bool asked;
  final VoidCallback onAsked;

  static const _icons = {
    'supplies': Icons.inventory_2_outlined,
    'loans': Icons.savings_outlined,
    'staff': Icons.badge_outlined,
    'website': Icons.language_rounded,
  };

  static const _texts = {
    'supplies': 'Detergent, hangers and bags at wholesale prices',
    'loans': 'Quick loans for machines and a bigger shop',
    'staff': 'Attendance, salaries and riders in one place',
    'website': 'A web page for your shop, with online booking',
  };

  Future<void> _ask(BuildContext context) async {
    try {
      final result = await api.post('interest/$id');
      if (context.mounted) showMessage(context, result['message']);
      onAsked();
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: softCard(radius: 18),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: const Color(0xFFEEF4F3)),
            alignment: Alignment.center,
            child: Icon(_icons[id] ?? Icons.auto_awesome_rounded, color: midnight),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: brandYellow, borderRadius: BorderRadius.circular(6)),
                      child: const Text(
                        'SOON',
                        style: TextStyle(color: midnight, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: .6),
                      ),
                    ),
                  ],
                ),
                if (_texts[id] case final text?) Text(text, style: const TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          asked
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.notifications_active_rounded, color: deepGold, semanticLabel: "We'll let you know"),
                )
              : TextButton(onPressed: () => _ask(context), child: const Text('Notify me')),
        ],
      ),
    ),
  );
}

/// Tools as glassy tiles, three to a row.
class _ToolGrid extends StatelessWidget {
  const _ToolGrid(this.tools);
  final List<(IconData, String, VoidCallback)> tools;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = (box.maxWidth - 20) / 3;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (icon, label, onTap) in tools)
            SizedBox(
              width: width,
              child: Pressable(
                onTap: onTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0xFFEEF4F3)]),
                    border: Border.all(color: hairline),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: midnight),
                        alignment: Alignment.center,
                        child: Icon(icon, color: brandYellow, size: 20),
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: const TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// A dashboard: a dark header with one large figure, then the rest on white.
class _Dashboard extends StatefulWidget {
  const _Dashboard({required this.path, required this.header, required this.body});
  final String path;
  final List<Widget> Function(Json data, VoidCallback reload) header, body;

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
    if (_data == null) return const PageLoader();
    return ColoredBox(
      color: pageGrey,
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
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 44),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.header(_data!, _load)),
                  ),
                ],
              ),
            ),
            // The white page rises over the header with rounded corners.
            Transform.translate(
              offset: const Offset(0, -24),
              child: Container(
                decoration: const BoxDecoration(
                  color: pageGrey,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                ),
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.body(_data!, _load)),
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
        Flexible(
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        ),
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

/// Big tiles for the things a laundry does most, cream with a gold rim.
class _Shortcuts extends StatelessWidget {
  const _Shortcuts(this.items);
  final List<(IconData, String, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, (icon, label, onTap)) in items.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: Pressable(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFFCF5), Color(0xFFFBF1DD)]),
                border: Border.all(color: const Color(0xFFE8CF9C)),
                boxShadow: const [BoxShadow(color: Color(0x12101E38), blurRadius: 10, offset: Offset(0, 4))],
              ),
              child: Column(
                children: [
                  Icon(icon, color: deepGold, size: 26),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

/// Orders by stage as a horizontal stepper with counts, from pickup to delivery.
class _Stepper extends StatelessWidget {
  const _Stepper(this.steps, {this.unassigned = false});
  final Json steps;

  /// Shows orders nobody accepted yet. Left out for a laundry, whose jobs are all accepted.
  final bool unassigned;

  @override
  Widget build(BuildContext context) {
    final stages = [if (unassigned) ('Unassigned', 'placed'), ('Pickup', 'pickup'), ('Cleaning', 'cleaning'), ('Ready', 'ready'), ('Delivery', 'delivery')];
    return Pressable(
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
