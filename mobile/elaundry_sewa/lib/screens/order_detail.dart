import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../place.dart';
import '../state.dart';
import '../ui.dart';
import 'friend_games.dart';
import 'problems.dart';
import 'track.dart';

/// Order tracking for the customer. Refreshes itself while open.
class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.order});
  final Order order;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late Order _order = widget.order;
  Track? _track;
  Timer? _timer;
  bool _pinning = false;

  @override
  void initState() {
    super.initState();
    _refresh(quiet: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Asks again sooner while the rider is moving (every 5 seconds), and stops once the order is finished.
  void _next() {
    _timer?.cancel();
    if (!mounted || !_order.active) return;
    _timer = Timer(_track?.refresh ?? const Duration(seconds: 20), () => _poll());
  }

  Future<void> _poll() async {
    try {
      final track = Track.fromJson(await api.get('orders/${_order.id}/track'));
      // The stage moved on: the order itself has news too (history, PIN, rating).
      final order = track.status != _order.status ? await api.order(_order.id) : _order;
      if (mounted) {
        setState(() {
          _track = track;
          _order = order;
        });
      }
    } on ApiException {
      // Offline for a moment: keep showing the last place.
    }
    _next();
  }

  Future<void> _refresh({bool quiet = false}) async {
    try {
      final order = await api.order(_order.id);
      final track = Track.fromJson(await api.get('orders/${order.id}/track'));
      if (mounted) {
        setState(() {
          _order = order;
          _track = track;
        });
      }
    } on ApiException catch (e) {
      if (mounted && !quiet) showMessage(context, e.message);
    }
    _next();
  }

  /// The customer shares where they are once, so the rider finds the door and the arrival time is closer.
  Future<void> _pin() async {
    setState(() => _pinning = true);
    try {
      final here = await Place.ask();
      final track = Track.fromJson(await api.post('orders/${_order.id}/pin', {'latitude': here.lat, 'longitude': here.lng}));
      if (mounted) setState(() => _track = track);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _pinning = false);
    }
  }

  Future<void> _call(String phone) => launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')));

  Future<void> _cancel() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this order?'),
        content: const Text('Nothing will be collected and you pay nothing.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep order')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Cancel order')),
        ],
      ),
    );
    if (sure != true) return;
    try {
      final order = Order.fromJson(await api.post('orders/${_order.id}/cancel'));
      if (mounted) setState(() => _order = order);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
      _refresh(quiet: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _order;
    final t = _track;
    return Scaffold(
      appBar: AppBar(title: const Text('Track order')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
          TrackHero(order: o, track: t),
          const SizedBox(height: 12),
          if (t?.leg != null && (t!.live || t.home != null || t.shop != null)) ...[
            Stack(children: [
              TrackMap(track: t),
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)]),
                  child: Text(
                    t.live ? 'Rider updated ${seenAgo(t.riderAt!)}' : t.leg == 'pickup' ? 'Map goes live when the rider sets off' : 'Map goes live when your rider sends their location',
                    style: const TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 12),
          ],
          if (t?.leg == 'pickup' && t?.home == null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: softCard(),
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(14, 4, 10, 4),
                leading: const Icon(Icons.my_location_rounded, color: deepGold),
                title: const Text('Help your rider find you', style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
                subtitle: const Text('Share your location once for this pickup. It shows the arrival time too.'),
                trailing: _pinning ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : TextButton(onPressed: _pin, child: const Text('Share')),
              ),
            ),
          if (o.servicerName != null && o.active)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: softCard(),
              child: Row(children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(color: ivory, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const Icon(Icons.local_laundry_service_rounded, color: deepGold),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(o.servicerName!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink)),
                    Text(t?.live == true ? 'Your rider is on the move' : 'Your laundry', style: const TextStyle(color: muted, fontSize: 13)),
                  ]),
                ),
                if (o.servicerPhone?.isNotEmpty ?? false)
                  IconButton.filled(
                    tooltip: 'Call ${o.servicerName}',
                    style: IconButton.styleFrom(backgroundColor: midnight, foregroundColor: champagne),
                    onPressed: () => _call(o.servicerPhone!),
                    icon: const Icon(Icons.call_rounded),
                  ),
              ]),
            ),
          if (o.pin != null && o.active)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              decoration: BoxDecoration(color: const Color(0xFFFBF5E8), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFEBDDBE))),
              child: Row(children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Delivery PIN', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink)),
                    SizedBox(height: 2),
                    Text('Share it only when you have your clothes back.', style: TextStyle(color: muted, fontSize: 12.5)),
                  ]),
                ),
                PinBoxes(o.pin!),
              ]),
            ),
          if (o.status != 'Cancelled' && o.steps.containsKey(o.status)) OrderTimeline(o),
          // One friend's game that fits the wait, which the customer can close for this order.
          OrderGameCard(key: ValueKey(o.status), order: o),
          if (o.coinsEarned > 0)
            Card(
              child: ListTile(
                leading: const Icon(Icons.monetization_on_rounded, color: coinGold),
                title: Text('You earned ${o.coinsEarned} coins'),
                subtitle: const Text('Use them on your next order.'),
              ),
            ),
          if (o.canRate)
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: o.stars == null ? const Icon(Icons.star_outline_rounded, color: coinGold) : null,
                title: o.stars == null ? Text('Rate ${o.shop ?? 'your laundry'}') : Align(alignment: Alignment.centerLeft, child: Stars(o.stars!, size: 24)),
                subtitle: o.comment == null ? null : Text(o.comment!),
                trailing: Text(o.stars == null ? 'Rate' : 'Change', style: const TextStyle(color: brandBlue, fontWeight: FontWeight.w600)),
                onTap: () async {
                  if (await rateOrder(context, o)) _refresh();
                },
              ),
            ),
          if (o.servicerName != null && !o.active)
            Card(
              child: ListTile(
                leading: const Icon(Icons.local_laundry_service_outlined, color: brandTeal),
                title: Text(o.servicerName!),
                subtitle: SelectableText('Your laundry · ${o.servicerPhone ?? ''}'),
              ),
            ),
          if (o.delivery != null)
            Card(
              child: Column(children: [
                if (o.pickup != null) ListTile(leading: const Icon(Icons.upload_outlined, color: brandTeal), title: const Text('Pickup'), subtitle: Text(o.pickupText!)),
                ListTile(leading: const Icon(Icons.download_outlined, color: brandTeal), title: Text(o.atCounter ? 'Ready to collect' : 'Delivery'), subtitle: Text(o.delivery!.label)),
              ]),
            ),
          if (o.address != null)
            Card(
              child: ListTile(leading: const Icon(Icons.place_outlined, color: brandTeal), title: Text(o.address!.label), subtitle: Text(o.address!.full)),
            ),
          OrderContents(o),
          ProblemsSection(order: o),
          if (o.canCancel) TextButton(onPressed: _cancel, child: const Text('Cancel order')),
        ]),
      ),
    );
  }
}

/// Asks for stars and a comment. True when saved.
Future<bool> rateOrder(BuildContext context, Order order) async =>
    await showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _RatingSheet(order)) ?? false;

class _RatingSheet extends StatefulWidget {
  const _RatingSheet(this.order);
  final Order order;

  @override
  State<_RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends State<_RatingSheet> {
  late int _stars = widget.order.stars ?? 0;
  late final _comment = TextEditingController(text: widget.order.comment);

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await api.post('orders/${widget.order.id}/rating', {'stars': _stars, 'comment': _comment.text.trim()});
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('How was ${widget.order.shop ?? 'your laundry'}?', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: i == 1 ? '1 star' : '$i stars',
                  iconSize: 40,
                  color: coinGold,
                  icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded),
                  onPressed: () => setState(() => _stars = i),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(controller: _comment, maxLength: 300, minLines: 2, maxLines: 4, decoration: const InputDecoration(hintText: 'What went well, or what could be better? (optional)')),
            const SizedBox(height: 8),
            const Text('Other customers see your first name and comment.', style: TextStyle(color: muted, fontSize: 13)),
            const SizedBox(height: 12),
            BusyButton(label: 'Save rating', onPressed: _stars == 0 ? null : _save),
          ]),
        ),
      );
}

class OrderTimeline extends StatelessWidget {
  const OrderTimeline(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final steps = order.steps.entries.toList();
    final current = steps.indexWhere((s) => s.key == order.status);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          for (final (i, step) in steps.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Icon(i <= current ? Icons.check_circle_rounded : Icons.circle_outlined, size: 22, color: i <= current ? brandTeal : const Color(0xFFB4C2D0)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    step.value,
                    style: TextStyle(color: i <= current ? ink : muted, fontWeight: i == current ? FontWeight.w700 : FontWeight.w400),
                  ),
                ),
                if (order.history[step.key] case final at?) Text(DateFormat('d MMM, h:mm a').format(at), style: const TextStyle(color: muted, fontSize: 12)),
              ]),
            ),
        ]),
      ),
    );
  }
}
