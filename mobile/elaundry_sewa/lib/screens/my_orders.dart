import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../photos.dart';
import '../state.dart';
import '../ui.dart';
import 'order_detail.dart';

/// The Orders tab: orders still on their way under Active, the rest under Past, as on the redesign board.
class MyOrdersView extends StatefulWidget {
  const MyOrdersView({super.key, required this.openCart});

  /// Opens the cart, after Reorder has filled it.
  final VoidCallback openCart;

  @override
  State<MyOrdersView> createState() => _MyOrdersViewState();
}

class _MyOrdersViewState extends State<MyOrdersView> {
  late Future<List<Order>> _orders = api.orders();
  bool _past = false;

  void _reload() => setState(() {
    _orders = api.orders();
  });

  Future<void> _open(Order order) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(order: order)));
    _reload();
  }

  /// Fills the cart from the laundry's current prices with the same clothes, and opens it.
  Future<void> _reorder(Order order) async {
    try {
      final shopId = order.shopId;
      if (shopId == null) throw ApiException("This laundry isn't taking orders in the app now.");
      await cart.choose(shopId);
      var missed = 0;
      for (final line in order.items) {
        final name = line.name.toLowerCase();
        final match = cart.catalog!.items.where((i) => i.name.toLowerCase() == name).firstOrNull;
        if (match == null) {
          missed += line.count;
        } else {
          cart.add(match, line.count);
        }
      }
      if (!mounted) return;
      if (cart.pieces == 0) {
        showMessage(context, "These clothes aren't on ${order.shop ?? 'the laundry'}'s price list any more.");
        return;
      }
      if (missed > 0) showMessage(context, '$missed ${missed == 1 ? 'piece is' : 'pieces are'} no longer on the price list.');
      widget.openCart();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My orders'), backgroundColor: pageGrey),
      backgroundColor: pageGrey,
      body: FutureBuilder<List<Order>>(
        future: _orders,
        builder: (context, snap) {
          if (snap.hasError) {
            final e = snap.error;
            return ErrorNote(message: e is ApiException ? e.message : 'Could not load your orders.', onRetry: _reload);
          }
          if (!snap.hasData) return const PageLoader();
          final all = snap.data!;
          final active = [
            for (final o in all)
              if (o.active) o,
          ];
          final past = [
            for (final o in all)
              if (!o.active) o,
          ];
          final shown = _past ? past : active;
          return RefreshIndicator(
            onRefresh: () async {
              _reload();
              await _orders;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
              children: [
                TabSwitch(
                  labels: ['Active (${active.length})', 'Past (${past.length})'],
                  selected: _past ? 1 : 0,
                  onSelected: (i) => setState(() => _past = i == 1),
                ),
                const SizedBox(height: 18),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: EmptyNote(
                      icon: Icons.receipt_long_outlined,
                      title: _past ? 'No past orders yet' : 'No orders on the way',
                      detail: _past ? 'Delivered and cancelled orders show up here.' : 'Book a pickup from Home and follow it here.',
                    ),
                  )
                else ...[
                  Text(
                    _past ? 'Past orders' : (shown.length == 1 ? 'Active order' : 'Active orders'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: ink),
                  ),
                  const SizedBox(height: 10),
                  for (final o in shown)
                    _past ? PastOrderCard(order: o, onTap: () => _open(o), onReorder: () => _reorder(o)) : ActiveOrderCard(order: o, onTap: () => _open(o)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Where the order is, as a picture on a cream tile (a van out for delivery, a washer while cleaning)
/// with the stage's icon in its colour on the corner.
class OrderThumb extends StatelessWidget {
  const OrderThumb(this.order, {super.key, this.size = 58});
  final Order order;
  final double size;

  @override
  Widget build(BuildContext context) {
    final stage = JobStage.of(order, late: false);
    final badge = (size * .36).clamp(18.0, 30.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: creamTile(radius: 14),
            alignment: Alignment.center,
            child: Photo(orderStatusPhoto(order.status, atCounter: order.atCounter), size: size * .8),
          ),
          Positioned(
            right: -4,
            bottom: -4,
            child: Container(
              width: badge,
              height: badge,
              decoration: BoxDecoration(
                color: stage.colour,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Icon(stage.icon, size: badge * .58, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

final _day = DateFormat('EEE, d MMM, h:mm a');

/// An icon and a line of facts, for order cards.
class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.label, this.value);
  final IconData icon;
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      children: [
        Icon(icon, size: 17, color: muted),
        const SizedBox(width: 8),
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: const TextStyle(color: ink, fontSize: 13.5, fontWeight: FontWeight.w500),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(color: ink, fontSize: 13.5),
          ),
        ),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.order, {required this.chip});
  final Order order;
  final Widget chip;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      OrderThumb(order),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Order #${order.number}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink),
            ),
            const SizedBox(height: 5),
            chip,
          ],
        ),
      ),
      Text(
        rupees(order.amount),
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: ink),
      ),
    ],
  );
}

/// An order on its way: what happened, when it comes back, and the stages as a line of dots.
class ActiveOrderCard extends StatelessWidget {
  const ActiveOrderCard({super.key, required this.order, required this.onTap});
  final Order order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final picked = order.history['PickedUp'];
    return Pressable(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: glassCard(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(
              order,
              chip: StageChip(label: order.statusLabel, colour: JobStage.of(order, late: false).colour),
            ),
            const SizedBox(height: 6),
            if (picked != null) _Fact(Icons.event_available_outlined, order.atCounter ? 'Handed in' : 'Picked up', _day.format(picked)),
            if (picked == null && order.pickupText != null) _Fact(Icons.schedule_rounded, 'Pickup', order.pickupText!),
            if (order.delivery != null) _Fact(Icons.local_shipping_outlined, order.atCounter ? 'Ready by' : 'Expected delivery', order.delivery!.label),
            const SizedBox(height: 14),
            OrderStages(order),
          ],
        ),
      ),
    );
  }
}

/// A finished order, with Track details and Reorder.
class PastOrderCard extends StatelessWidget {
  const PastOrderCard({super.key, required this.order, required this.onTap, required this.onReorder});
  final Order order;
  final VoidCallback onTap, onReorder;

  @override
  Widget build(BuildContext context) {
    final picked = order.history['PickedUp'], done = order.history['Completed'] ?? order.history['Cancelled'];
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: glassCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Header(
                  order,
                  chip: StageChip(label: order.statusLabel, colour: JobStage.of(order, late: false).colour),
                ),
                const SizedBox(height: 4),
                if (picked != null) _Fact(Icons.event_available_outlined, order.atCounter ? 'Handed in' : 'Picked up', _day.format(picked)),
                if (done != null)
                  _Fact(
                    Icons.local_shipping_outlined,
                    order.status == 'Cancelled' ? 'Cancelled' : (order.atCounter ? 'Collected' : 'Delivered'),
                    _day.format(done),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    side: const BorderSide(color: hairline, width: 1.2),
                  ),
                  onPressed: onTap,
                  icon: const Icon(Icons.local_shipping_outlined, size: 19),
                  label: const Text('Track details'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: order.shopId == null || order.items.isEmpty ? null : onReorder,
                  icon: const Icon(Icons.replay_rounded, size: 19),
                  label: const Text('Reorder'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The stages of an order as dots joined by a line: green when passed, a ring at the stage it is in.
class OrderStages extends StatelessWidget {
  const OrderStages(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final stages = order.atCounter
        ? const [('PickedUp', 'Handed\nin'), ('Washing', 'In\ncleaning'), ('Ready', 'Ready'), ('Completed', 'Collected')]
        : const [
            ('Confirmed', 'Order\nplaced'),
            ('PickedUp', 'Picked\nup'),
            ('Washing', 'In\ncleaning'),
            ('InDelivery', 'Out for\ndelivery'),
            ('Completed', 'Delivered'),
          ];
    const order_ = ['Confirmed', 'ForPickup', 'PickedUp', 'Washing', 'Ready', 'InDelivery', 'Completed'];
    final at = order_.indexOf(order.status);
    const green = Color(0xFF16A34A);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (status, label)) in stages.indexed) ...[
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: Container(height: 2, color: i == 0 ? Colors.transparent : (order_.indexOf(status) <= at ? green : hairline))),
                    _dot(
                      order_.indexOf(status) < at || order.status == 'Completed',
                      order_.indexOf(status) == at || (status == 'Washing' && order.status == 'Ready' && !order.atCounter),
                    ),
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i == stages.length - 1 ? Colors.transparent : (order_.indexOf(stages[i + 1].$1) <= at ? green : hairline),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    color: order_.indexOf(status) <= at ? ink : muted,
                    fontWeight: order_.indexOf(status) == at ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static Widget _dot(bool done, bool current) {
    const green = Color(0xFF16A34A);
    if (done && !current) {
      return Container(
        width: 20,
        height: 20,
        decoration: const BoxDecoration(color: green, shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, size: 14, color: Colors.white),
      );
    }
    if (current) {
      return Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: green, width: 2),
        ),
        alignment: Alignment.center,
        child: Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(color: green, shape: BoxShape.circle),
        ),
      );
    }
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFC9D1DB), width: 2),
      ),
    );
  }
}
