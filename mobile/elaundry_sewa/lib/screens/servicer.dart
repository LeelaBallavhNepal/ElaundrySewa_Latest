import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../job_alerts.dart';
import '../live_share.dart';
import '../notifications.dart';
import '../models.dart';
import '../push.dart';
import '../state.dart';
import '../ui.dart';
import 'my_orders.dart' show OrderStages, OrderThumb;
import 'account.dart';
import 'counter.dart';
import 'dashboard.dart';
import 'notifications.dart';
import 'order_detail.dart';
import 'problems.dart';
import 'shop.dart';
import 'tags.dart';
import 'vendor_wallet.dart';

class ServicerHome extends StatefulWidget {
  const ServicerHome({super.key});

  @override
  State<ServicerHome> createState() => _ServicerHomeState();
}

class _ServicerHomeState extends State<ServicerHome> {
  int _tab = 0;
  bool _finished = false;
  int _loads = 0;

  /// The Walk-in order button slides away while they scroll down the list.
  final _fab = ScrollHider();
  bool _alerting = false;
  final _subs = <StreamSubscription<dynamic>>[];
  static const _titles = ['Home', 'New jobs', 'My jobs', 'My shop', 'Account'];

  /// New orders are noticed while the app is open, and pushed to the phone when it is closed.
  void _startAlerts() {
    if (_alerting) return;
    _alerting = true;
    _subs
      ..add(jobAlerts.arrived.listen(_arrived))
      ..add(
        jobAlerts.openNewRequests.listen((_) {
          if (mounted) _show(1);
        }),
      )
      ..add(notes.opens.listen(_openNote));
    jobAlerts.start();
    notes.start();
    push.start();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    jobAlerts.stop();
    _fab.dispose();
    super.dispose();
  }

  /// A tapped alert: new orders, the job it is about, the fee wallet or the shop's ratings.
  void _openNote(AppNote n) {
    if (!mounted) return;
    Navigator.popUntil(context, (route) => route.isFirst);
    switch (n.action) {
      case 'jobs' when n.orderId == null:
        _show(1);
      case 'jobs':
        setState(() => _tab = 2);
      case 'wallet':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const FeeWalletScreen()));
      case 'reviews':
        setState(() => _tab = 3);
      case 'problems':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const ProblemsListScreen(base: 'shop/problems')));
    }
  }

  void _show(int tab) {
    if (tab == 1) jobAlerts.markSeen();
    setState(() => _tab = tab);
  }

  void _arrived(List<NewJob> jobs) {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    // The lists on screen show the new orders straight away.
    if (_tab <= 1) setState(() => _loads++);
    if (_tab == 1) return jobAlerts.markSeen();
    final more = jobs.length > 1 ? ' and ${jobs.length - 1} more' : '';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('New order ${jobs.first.summary}$more'),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(label: 'View', onPressed: () => _show(1)),
        ),
      );
  }

  Future<void> _open(Order job, VoidCallback reload) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(job: job)));
    reload();
  }

  Future<void> _decline(Order job, VoidCallback reload) async {
    final sure = await confirm(context, title: 'Decline ${job.number}?', text: 'The order is cancelled and the customer sees that.', action: 'Decline');
    if (!sure) return;
    try {
      await api.post('jobs/${job.id}/decline');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
    reload();
  }

  Future<void> _walkIn() async {
    final id = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const CounterOrderScreen()));
    if (id == null || !mounted) return;
    setState(() {
      _tab = 2;
      _finished = false;
      _loads++;
    });
  }

  Future<void> _findByTag() async {
    final job = await Navigator.push<Order>(context, MaterialPageRoute(builder: (_) => const FindByTagScreen()));
    if (job == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(job: job)));
    if (mounted) setState(() => _loads++);
  }

  Future<void> _accept(Order job) async {
    final Order accepted;
    try {
      accepted = Order.fromJson(await api.post('jobs/${job.id}/accept'));
    } on ApiException catch (e) {
      if (e.code != 'wallet-low' || !mounted) rethrow;
      await openFeeWallet(context, reason: e.message);
      if (mounted) setState(() => _loads++);
      return;
    }
    if (!mounted) return;
    setState(() => _tab = 2);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(job: accepted)));
  }

  @override
  Widget build(BuildContext context) {
    if (!session.account!.approved) return const _WaitingForApproval();
    if (!_alerting) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _startAlerts() : null);
    return Scaffold(
      appBar: PartnerAppBar(
        title: _tab == 0 ? null : _titles[_tab],
        actions: [
          if (_tab == 2) IconButton(tooltip: 'Find a piece by its tag', icon: const Icon(Icons.qr_code_scanner_rounded), onPressed: _findByTag),
          IconButton(
            tooltip: 'Reported problems',
            icon: const Icon(Icons.report_problem_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProblemsListScreen(base: 'shop/problems'))),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Transform.scale(
              scale: .85,
              child: NotificationBell(
                light: true,
                plain: true,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen(laundry: true))),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: _tab != 1 && _tab != 2
          ? null
          : _fab.hide(FloatingActionButton.extended(onPressed: _walkIn, icon: const Icon(Icons.add_rounded), label: const Text('Walk-in order'))),
      body: SafeArea(
        child: _fab.listen(switch (_tab) {
          0 => LaundryDashboard(
            key: ValueKey(_loads),
            openNew: () => _show(1),
            openJobs: () => setState(() {
              _tab = 2;
              _finished = false;
            }),
            openShop: () => setState(() => _tab = 3),
            walkIn: _walkIn,
            scanTag: _findByTag,
          ),
          3 => const ShopView(),
          4 => const AccountView(),
          _ => Column(
            children: [
              if (_tab == 1) LowWalletNotice(key: ValueKey(_loads)),
              if (_tab == 2)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TabSwitch(labels: const ['Open', 'Finished'], selected: _finished ? 1 : 0, onSelected: (i) => setState(() => _finished = i == 1)),
                ),
              Expanded(
                child: LoadedList<Order>(
                  key: ValueKey((_tab, _finished, _loads)),
                  load: () => api.jobs(
                    _tab == 1
                        ? 'available'
                        : _finished
                        ? 'done'
                        : 'mine',
                  ),
                  empty: EmptyNote(
                    icon: Icons.local_laundry_service_outlined,
                    title: _tab == 1
                        ? 'No new jobs right now'
                        : _finished
                        ? 'No finished jobs yet'
                        : 'You have no open jobs',
                    detail: _tab == 1 ? 'New orders show up here by themselves.' : 'Pull down to refresh.',
                  ),
                  itemBuilder: (context, job, reload) => _tab == 1
                      ? JobCard(
                          job: job,
                          fresh: true,
                          footer: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              BusyButton(label: 'Accept job', icon: Icons.check_circle_outline_rounded, onPressed: () => _accept(job)),
                              if (job.canDecline)
                                Center(
                                  child: TextButton(onPressed: () => _decline(job, reload), child: const Text('Decline')),
                                ),
                            ],
                          ),
                        )
                      : JobCard(job: job, onTap: () => _open(job, reload)),
                ),
              ),
            ],
          ),
        }),
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: jobAlerts,
        builder: (context, _) => PillNavBar(
          selected: _tab,
          background: pageGrey,
          dark: true,
          onSelected: _show,
          items: [
            const PillNavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
            PillNavItem(Icons.notifications_none_rounded, Icons.notifications_rounded, 'New', badge: jobAlerts.fresh.length),
            const PillNavItem(Icons.local_shipping_outlined, Icons.local_shipping_rounded, 'My jobs'),
            const PillNavItem(Icons.storefront_outlined, Icons.storefront_rounded, 'My shop'),
            const PillNavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Account'),
          ],
        ),
      ),
    );
  }
}

class _WaitingForApproval extends StatelessWidget {
  const _WaitingForApproval();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: EmptyNote(
        icon: Icons.hourglass_top_rounded,
        title: 'Waiting for approval',
        detail: 'We check every servicer before they can see customer orders.',
        action: Column(
          children: [
            BusyButton(label: 'Check again', onPressed: session.refresh),
            TextButton(onPressed: session.signOut, child: const Text('Sign out')),
          ],
        ),
      ),
    );
  }
}

class JobScreen extends StatefulWidget {
  const JobScreen({super.key, required this.job});
  final Order job;

  @override
  State<JobScreen> createState() => _JobScreenState();
}

class _JobScreenState extends State<JobScreen> {
  late Order _job = widget.job;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// Lists leave out the tags and the history.
  Future<void> _refresh() async {
    try {
      final job = await api.job(_job.id);
      if (mounted) setState(() => _job = job);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _invoice() async {
    try {
      final invoice = await api.get('shop/orders/${_job.id}/invoice');
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MessageScreen(title: 'Invoice ${invoice['number']}', message: invoice['message']),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  /// Cleaning starts only once each piece has its QR tag: offers to make and print them now.
  Future<void> _needTags() async {
    final make = await confirm(
      context,
      title: 'Tag the clothes first',
      text: 'Make ${_job.pieces} QR ${_job.pieces == 1 ? 'tag' : 'tags'}, print them and put one on each piece. Then start cleaning.',
      action: 'Make tags',
    );
    if (!make || !mounted) return;
    try {
      final tagged = Order.fromJson(await api.post('jobs/${_job.id}/tags'));
      if (!mounted) return;
      setState(() => _job = tagged);
      await printTags(context, tagged);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _advance() async {
    String? pin;
    int? donated;
    if (_job.status == 'ForPickup') {
      final counted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Did you count ${_job.pieces} pieces?'),
          content: const Text('Count the clothes with the customer before you take them.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not yet')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text('Yes, ${_job.pieces} pieces')),
          ],
        ),
      );
      if (counted != true || !mounted) return;
      if (_job.donatePieces > 0) {
        donated = await showDialog<int>(
          context: context,
          builder: (_) => _DonatedDialog(promised: _job.donatePieces),
        );
        if (donated == null) return;
      }
    } else if (_job.status == 'PickedUp' && _job.tags.isEmpty) {
      // Every piece gets a QR tag before it goes in the wash; the server refuses otherwise.
      return _needTags();
    } else if (_job.status == 'InDelivery') {
      pin = await showDialog<String>(
        context: context,
        builder: (_) => PinDialog(amount: _job.amount, cash: !_job.paidOnline),
      );
      if (pin == null) return;
    } else if (_job.atCounter && _job.status == 'Ready') {
      final paid = await confirm(
        context,
        title: 'Collect ${rupees(_job.amount)}',
        text: 'Take the payment, then hand over all ${_job.pieces} pieces.',
        action: 'Handed over',
      );
      if (!paid) return;
    }
    Future<Order> send({bool skipScan = false}) async =>
        Order.fromJson(await api.post('jobs/${_job.id}/advance', {'from': _job.status, 'pin': pin, 'skipScan': skipScan, 'donated': ?donated}));
    Order job;
    try {
      job = await send();
    } on ApiException catch (e) {
      if (e.code == 'tags-needed' && mounted) return _needTags();
      if (e.code != 'pieces-missing' || !mounted) rethrow;
      final anyway = await confirm(context, title: 'Some pieces are not scanned', text: e.message, action: 'Continue anyway');
      if (!anyway) return;
      job = await send(skipScan: true);
    }
    liveShare.jobChanged(job.id, job.status);
    if (mounted) setState(() => _job = job);
  }

  Future<void> _share({required bool announce}) async {
    try {
      await liveShare.start(_job.id, announce: announce);
      if (announce) await _refresh();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    final action = job.nextAction;
    return Scaffold(
      appBar: PartnerAppBar(
        title: '#${job.number}',
        actions: [if (job.atCounter) IconButton(tooltip: 'Invoice', icon: const Icon(Icons.receipt_long_outlined), onPressed: _invoice)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (job.onTrip) ...[TripCard(job: job, onShare: _share), const SizedBox(height: 12)],
          // Who and when, with the garments' picture and the stage in its colour. On a trip the card above has the
          // address, the call and the directions.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: glassCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OrderThumb(job, size: 76),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: StageChip.of(JobStage.of(job), label: job.overdue ? null : job.statusLabel),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.person_outline_rounded, size: 18, color: muted),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  job.customer ?? '',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink),
                                ),
                              ),
                            ],
                          ),
                          if ((job.phone?.isNotEmpty ?? false) && !job.onTrip)
                            InkWell(
                              onTap: () => launchUrl(Uri(scheme: 'tel', path: job.phone!.replaceAll(' ', ''))),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  children: [
                                    const Icon(Icons.call_outlined, size: 18, color: muted),
                                    const SizedBox(width: 6),
                                    Text(
                                      job.phone!,
                                      style: const TextStyle(color: deepTeal, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (job.address != null && !job.onTrip) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.place_outlined, size: 18, color: muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: SelectableText(job.address!.full, style: const TextStyle(color: Color(0xFF3B4656), height: 1.35)),
                      ),
                    ],
                  ),
                ],
                if (job.delivery != null) ...[
                  const Divider(height: 22, color: hairline),
                  if (job.pickup != null)
                    Text(
                      'Pickup: ${job.pickupText}',
                      style: TextStyle(color: ink, fontWeight: job.pickupNow ? FontWeight.w800 : FontWeight.w600),
                    ),
                  Text(
                    '${job.atCounter ? 'Ready' : 'Delivery'}: ${job.delivery!.label}',
                    style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
                  ),
                ],
                if (job.active) ...[const SizedBox(height: 14), OrderStages(job)],
              ],
            ),
          ),
          const SizedBox(height: 4),
          if (job.active || job.tags.isNotEmpty) TagsCard(job: job, onChanged: (j) => setState(() => _job = j)),
          OrderContents(job),
          if (job.earnings != null && job.status != 'Cancelled')
            Container(margin: const EdgeInsets.symmetric(vertical: 4), padding: const EdgeInsets.all(16), decoration: glassCard(), child: JobMoney(job)),
          if (job.status != 'Cancelled') OrderTimeline(job),
        ],
      ),
      bottomNavigationBar: action == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: BusyButton(label: action, onPressed: _advance),
              ),
            ),
    );
  }
}

/// At pickup: how many of the promised old clothes for donation the laundry is taking.
class _DonatedDialog extends StatefulWidget {
  const _DonatedDialog({required this.promised});
  final int promised;

  @override
  State<_DonatedDialog> createState() => _DonatedDialogState();
}

class _DonatedDialogState extends State<_DonatedDialog> {
  late int _count = widget.promised;

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(Icons.volunteer_activism_rounded, color: Color(0xFF1A8F4C), size: 32),
    title: const Text('Donated clothes'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'The customer is donating ${widget.promised} old ${widget.promised == 1 ? 'piece' : 'pieces'}. Keep them apart from the order and count what you take.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.outlined(tooltip: 'One less', onPressed: _count > 0 ? () => setState(() => _count--) : null, icon: const Icon(Icons.remove_rounded)),
            SizedBox(
              width: 56,
              child: Text(
                '$_count',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
            ),
            IconButton.outlined(tooltip: 'One more', onPressed: _count < 100 ? () => setState(() => _count++) : null, icon: const Icon(Icons.add_rounded)),
          ],
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
      FilledButton(onPressed: () => Navigator.pop(context, _count), child: Text(_count == 0 ? 'None taken' : 'Took $_count')),
    ],
  );
}

/// At the door: the money to collect on a cash order, then the customer's four-digit PIN, which closes the delivery.
class PinDialog extends StatefulWidget {
  const PinDialog({super.key, required this.amount, required this.cash});
  final double amount;
  final bool cash;

  @override
  State<PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<PinDialog> {
  final _pin = TextEditingController();

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.cash ? 'Collect ${rupees(widget.amount)}' : 'Delivery PIN'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.cash
              ? 'Take ${rupees(widget.amount)} in cash, then ask the customer for the PIN in their app.'
              : 'Paid online: nothing to collect. Ask the customer for the PIN in their app.',
          style: const TextStyle(color: muted, height: 1.35),
        ),
        const SizedBox(height: 16),
        Semantics(
          label: "Customer's delivery PIN",
          child: TextField(
            controller: _pin,
            autofocus: true,
            maxLength: 4,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 14, color: ink),
            decoration: const InputDecoration(counterText: '', hintText: '••••'),
            onSubmitted: (pin) => Navigator.pop(context, pin.trim()),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
      TextButton(onPressed: () => Navigator.pop(context, _pin.text.trim()), child: const Text('Delivered')),
    ],
  );
}

/// On a pickup or delivery trip: where to go, with a call and directions, what to do at the door, and sharing the
/// rider's place with the customer.
class TripCard extends StatelessWidget {
  const TripCard({super.key, required this.job, required this.onShare});
  final Order job;
  final Future<void> Function({required bool announce}) onShare;

  /// Google Maps directions to the customer's address, in the maps app when there is one.
  static Uri directions(Address a) => Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': [a.street, if (a.landmark?.isNotEmpty ?? false) a.landmark!, a.city, '${a.state} ${a.pincode}'].join(', '),
  });

  @override
  Widget build(BuildContext context) {
    final pickup = job.status == 'ForPickup';
    final slot = pickup ? job.pickupText : job.delivery?.label;
    final phone = job.phone?.replaceAll(' ', '') ?? '';
    final address = job.address;
    const soft = Color(0xD9FFFFFF);
    return TealCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: champagne.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: champagne.withValues(alpha: .55)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(pickup ? Icons.shopping_bag_outlined : Icons.two_wheeler_rounded, size: 16, color: brandYellow),
                    const SizedBox(width: 6),
                    Text(
                      pickup ? 'PICKUP' : 'DELIVERY',
                      style: const TextStyle(color: brandYellow, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (slot != null)
                Expanded(
                  child: Text(
                    slot,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: soft, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            job.customer ?? 'Customer',
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.2),
          ),
          const SizedBox(height: 4),
          SelectableText(address?.full ?? job.area, style: const TextStyle(color: soft, fontSize: 14, height: 1.4)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _TripButton(
                  icon: Icons.call_rounded,
                  label: 'Call',
                  onTap: phone.isEmpty ? null : () => launchUrl(Uri(scheme: 'tel', path: phone)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TripButton(
                  icon: Icons.directions_rounded,
                  label: 'Directions',
                  gold: true,
                  onTap: address == null ? null : () => launchUrl(directions(address), mode: LaunchMode.externalApplication),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // What to do at the door.
          if (pickup) ...[
            _TripLine(
              icon: Icons.checklist_rounded,
              text: 'Count ${job.pieces} ${job.pieces == 1 ? 'piece' : 'pieces'} with the customer before you take them.',
            ),
            if (job.donatePieces > 0) _TripLine(icon: Icons.volunteer_activism_outlined, text: 'They also give up to ${job.donatePieces} old clothes away.'),
          ] else ...[
            _TripLine(
              icon: Icons.payments_outlined,
              text: job.paidOnline ? 'Paid online: nothing to collect.' : 'Collect ${rupees(job.amount)} in cash.',
              strong: !job.paidOnline,
            ),
            _TripLine(icon: Icons.pin_outlined, text: 'Hand over ${job.pieces} ${job.pieces == 1 ? 'piece' : 'pieces'}, then ask for their delivery PIN.'),
          ],
          const SizedBox(height: 6),
          ListenableBuilder(
            listenable: liveShare,
            builder: (context, _) {
              final on = liveShare.sharing(job.id);
              return Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: on ? .14 : .07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: on ? const Color(0x997BE0A4) : Colors.white.withValues(alpha: .18)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(on ? Icons.share_location_rounded : Icons.near_me_outlined, color: on ? const Color(0xFF7BE0A4) : brandYellow, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            on
                                ? 'Sharing live location'
                                : pickup
                                ? 'Leaving for the pickup?'
                                : 'Share your trip',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          Text(
                            on
                                ? '${job.customer ?? 'The customer'} can follow you on the map until you ${pickup ? 'pick up' : 'deliver'}.'
                                : 'The customer sees you on a map while this ${pickup ? 'pickup' : 'delivery'} lasts, and nothing after.',
                            style: const TextStyle(color: soft, fontSize: 12, height: 1.3),
                          ),
                          if (!on) ...[
                            const SizedBox(height: 10),
                            GoldPillButton(
                              label: pickup ? "I'm on my way" : 'Share my trip',
                              arrow: false,
                              icon: Icons.near_me_rounded,
                              onTap: () => onShare(announce: pickup),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (on)
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: Colors.white),
                        onPressed: liveShare.stop,
                        child: const Text('Stop'),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Call or Directions on the trip card: outlined in white, or gold for the main one.
class _TripButton extends StatelessWidget {
  const _TripButton({required this.icon, required this.label, required this.onTap, this.gold = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    final colour = gold ? midnight : Colors.white;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Pressable(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .45 : 1,
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: gold ? const LinearGradient(colors: [Color(0xFFF7D78E), champagne]) : null,
              color: gold ? null : Colors.white.withValues(alpha: .08),
              border: gold ? null : Border.all(color: Colors.white.withValues(alpha: .4)),
              boxShadow: gold ? const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))] : null,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            // Shrinks rather than overflows on a narrow phone or with large text.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20, color: colour),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(color: colour, fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One thing to do at the door, on the trip card.
class _TripLine extends StatelessWidget {
  const _TripLine({required this.icon, required this.text, this.strong = false});
  final IconData icon;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: brandYellow),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: strong ? brandYellow : const Color(0xE6FFFFFF),
              fontSize: strong ? 15 : 13.5,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
}

/// What the laundry earns from a job, and how the money reaches it. The figures add up line by line:
/// clothes + delivery − margin − laundry fee = earnings. The platform fee is the customer's, so it isn't taken from the
/// earnings here. On a cash order the platform fee, laundry fee and margin come from the wallet, and the coins the
/// customer used are paid back into it.
class JobMoney extends StatelessWidget {
  const JobMoney(this.job, {super.key});
  final Order job;

  @override
  Widget build(BuildContext context) {
    final cash = !job.paidOnline;
    final fee = job.platformFee ?? 0;
    final vendorFee = job.vendorFee ?? 0, margin = job.margin ?? 0;
    const note = TextStyle(color: muted, fontSize: 12.5, height: 1.35);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Your money', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        AmountRow('Clothes', job.clothes ?? job.earnings!),
        if ((job.deliveryFee ?? 0) > 0) AmountRow('Pickup and delivery', job.deliveryFee!),
        if (margin > 0) AmountRow('eLaundrySewa margin', -margin),
        if (vendorFee > 0) AmountRow('Laundry fee', -vendorFee),
        AmountRow('You earn', job.earnings!, bold: true),
        const Divider(height: 24),
        if (cash) ...[
          AmountRow('Collect from the customer', job.amount),
          if (fee > 0) AmountRow('Platform fee, from your wallet', -fee),
          if (vendorFee > 0) AmountRow('Laundry fee, from your wallet', -vendorFee),
          if (margin > 0) AmountRow('Margin, from your wallet', -margin),
          if (job.discount > 0) AmountRow('Coins the customer used, into your wallet', job.discount),
          const SizedBox(height: 4),
          Text(
            job.discount > 0
                ? 'The customer pays ${rupees(job.amount)} in cash. Their ${rupees(job.discount)} in coins is our discount: we add it to your wallet after delivery.'
                : 'The customer pays ${rupees(job.amount)} in cash.',
            style: note,
          ),
        ] else
          Text('Paid online. After delivery we add ${rupees(job.earnings!)} to your wallet, and you can withdraw it to your bank or UPI.', style: note),
      ],
    );
  }
}

/// A job as a card: the garments' picture, the number and its stage in that stage's colour, what the laundry earns,
/// and when it is picked up and due back. New jobs show where they are, ready to accept underneath.
class JobCard extends StatelessWidget {
  const JobCard({super.key, required this.job, this.onTap, this.footer, this.fresh = false});
  final Order job;
  final VoidCallback? onTap;
  final Widget? footer;

  /// Not accepted yet: marked New, with the area instead of the delivery time.
  final bool fresh;

  Widget _line(IconData icon, String text, {bool done = false}) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Icon(icon, size: 16, color: muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF3B4656), fontSize: 12.5),
          ),
        ),
        if (done) ...[const SizedBox(width: 4), const Icon(Icons.check_rounded, size: 16, color: Color(0xFF16A34A))],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final stage = fresh ? JobStage.newJob : JobStage.of(job);
    final pickedUp = job.history.containsKey('PickedUp');
    final card = Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      decoration: glassCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OrderThumb(job, size: 82),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '#${job.number}',
                              maxLines: 1,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        StageChip.of(stage, label: fresh ? 'New' : null),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          rupees(job.earnings ?? job.amount),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: ink),
                        ),
                        const Text('  |  ', style: TextStyle(color: hairline)),
                        Flexible(
                          child: Text(
                            '${job.pieces} ${job.pieces == 1 ? 'garment' : 'garments'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFF3B4656), fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                    if (fresh && job.area.isNotEmpty) _line(Icons.place_outlined, job.area),
                    if (job.atCounter)
                      _line(Icons.storefront_outlined, 'Walk-in${job.customer == null ? '' : ' · ${job.customer}'}')
                    else if (job.pickupText case final pickup?)
                      _line(Icons.event_outlined, 'Pickup: $pickup', done: pickedUp),
                    if (!fresh && job.delivery != null)
                      _line(Icons.local_shipping_outlined, '${job.atCounter ? 'Ready by' : 'Delivery'}: ${job.delivery!.label}'),
                  ],
                ),
              ),
              if (onTap != null)
                const Padding(
                  padding: EdgeInsets.only(top: 30),
                  child: Icon(Icons.chevron_right_rounded, color: ink),
                ),
            ],
          ),
          if (footer != null) ...[const SizedBox(height: 12), footer!],
        ],
      ),
    );
    return onTap == null ? card : Pressable(onTap: onTap, child: card);
  }
}
