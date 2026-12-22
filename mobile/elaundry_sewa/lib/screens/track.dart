import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../art.dart';
import '../models.dart';
import '../ui.dart';

/// Map pictures. OpenStreetMap's own tiles are fine for testing; a shop app needs a tile service with its own key,
/// given at build time: --dart-define=MAP_TILE_URL=https://.../{z}/{x}/{y}.png?key=... (see the app's README).
const mapTileUrl = String.fromEnvironment('MAP_TILE_URL', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
const mapAttribution = String.fromEnvironment('MAP_ATTRIBUTION', defaultValue: '© OpenStreetMap contributors');

class Spot {
  const Spot(this.lat, this.lng);
  static Spot? of(dynamic j) => j == null ? null : Spot((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble());
  final double lat, lng;
  LatLng get latLng => LatLng(lat, lng);
}

/// Where an order is, from /orders/{id}/track.
class Track {
  Track.fromJson(Json j)
      : status = j['status'],
        leg = j['leg'],
        onTheWay = j['onTheWay'] ?? false,
        rider = Spot.of(j['rider']),
        riderAt = j['rider'] == null ? null : DateTime.parse(j['rider']['at']).toLocal(),
        heading = (j['rider']?['heading'] as num?)?.toDouble(),
        home = Spot.of(j['home']),
        shop = Spot.of(j['shop']),
        shopName = j['shop']?['name'],
        eta = j['etaMinutes'],
        windowTo = j['windowTo'] == null ? null : DateTime.parse(j['windowTo']),
        refresh = Duration(seconds: j['refreshSeconds'] ?? 30);
  final String status;

  /// pickup or delivery while a trip is due; null otherwise.
  final String? leg;
  final bool onTheWay;
  final Spot? rider, home, shop;
  final DateTime? riderAt, windowTo;
  final double? heading;
  final String? shopName;
  final int? eta;
  final Duration refresh;

  bool get live => rider != null;
}

/// The five stages a customer follows, with the statuses that belong to each.
const _stages = [
  ('Order placed', Icons.receipt_long_rounded, ['Confirmed', 'ForPickup']),
  ('Picked up', Icons.local_shipping_outlined, ['PickedUp']),
  ('In process', Icons.local_laundry_service_outlined, ['Washing']),
  ('Ready', Icons.inventory_2_outlined, ['Ready', 'InDelivery']),
  ('Delivered', Icons.check_rounded, ['Completed']),
];

/// The top of order tracking: a teal card with what is happening, then the stages on a white card.
class TrackHero extends StatelessWidget {
  const TrackHero({super.key, required this.order, this.track});
  final Order order;
  final Track? track;

  (String, String) _lines() {
    final o = order;
    final t = track;
    String by(DateTime? at) => at == null ? '' : 'by ${DateFormat('h:mm a').format(at)}';
    if (o.status == 'Cancelled') return ('Order cancelled', 'You pay nothing for this order.');
    if (o.status == 'Completed') {
      final at = o.history['Completed'];
      return (o.atCounter ? 'Collected' : 'Delivered', at == null ? 'Fresh clothes, happy days.' : 'Your order was ${o.atCounter ? 'collected' : 'delivered'} on ${DateFormat('d MMM, h:mm a').format(at)}');
    }
    if (t?.eta case final eta?) {
      return (eta <= 2 ? 'Arriving now' : 'Arriving in $eta min', t!.leg == 'pickup' ? 'Your rider is coming to pick up' : 'Your clothes are on the way');
    }
    return switch (o.status) {
      'Confirmed' => ('Finding your laundry', 'We will tell you the moment they accept'),
      'ForPickup' => t?.onTheWay == true
          ? ('Rider on the way', 'Pickup ${by(t?.windowTo ?? o.pickup?.to)}')
          : ('Pickup ${o.pickupNow ? 'soon' : (o.pickup == null ? 'soon' : DateFormat('EEE, h a').format(o.pickup!.from))}', 'Pickup ${by(o.pickup?.to)}'),
      'PickedUp' => ('Picked up', 'Heading to ${o.shop ?? 'the laundry'}'),
      'Washing' => ('Being cleaned', o.delivery == null ? '' : 'Delivery ${o.delivery!.label}'),
      'Ready' => (o.atCounter ? 'Ready to collect' : 'Fresh and ready', o.delivery == null ? '' : '${o.atCounter ? 'Collect' : 'Delivery'} ${o.delivery!.label}'),
      'InDelivery' => ('Out for delivery', 'Arriving ${by(t?.windowTo ?? o.delivery?.to)}'),
      _ => (o.statusLabel, ''),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (headline, detail) = _lines();
    final current = _stages.indexWhere((s) => s.$3.contains(order.status));
    final done = order.status == 'Completed';
    final cancelled = order.status == 'Cancelled';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TealCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (track?.live == true) ...[const _LiveDot(), const SizedBox(width: 6)],
                Text(
                  track?.live == true ? 'LIVE · ${order.number}' : order.number,
                  style: const TextStyle(color: brandYellow, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.1),
                ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                if (done || cancelled) ...[
                  Container(
                    width: 30,
                    height: 30,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: brandYellow),
                    child: Icon(cancelled ? Icons.close_rounded : Icons.check_rounded, color: midnight, size: 20),
                  ),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(headline, style: const TextStyle(color: Colors.white, fontSize: 26, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.6)),
                ),
              ]),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(detail, style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 13.5, height: 1.3)),
              ],
            ]),
          ),
          const SizedBox(width: 6),
          ArtImage(done ? Art.basket : cancelled ? Art.package : current >= 3 ? Art.sparkles : current >= 1 ? Art.bubbles : Art.truck, size: 92),
        ]),
      ),
      if (!cancelled && current >= 0) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 12),
          decoration: softCard(radius: 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, s) in _stages.indexed) ...[
              if (i > 0)
                Expanded(
                  child: Container(
                    height: 2.5,
                    margin: const EdgeInsets.fromLTRB(0, 17, 0, 0),
                    decoration: BoxDecoration(color: i <= current ? const Color(0xFF14636A) : hairline, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              _StageDot(icon: s.$2, label: s.$1, state: i < current || done ? 2 : i == current ? 1 : 0),
            ],
          ]),
        ),
      ],
    ]);
  }
}

class _StageDot extends StatelessWidget {
  const _StageDot({required this.icon, required this.label, required this.state});
  final IconData icon;
  final String label;

  /// 0 to come, 1 now, 2 done.
  final int state;

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF14636A);
    return SizedBox(
      width: 58,
      child: Column(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: state == 0 ? const Color(0xFFF1EFEA) : teal,
            shape: BoxShape.circle,
            border: state == 1 ? Border.all(color: brandYellow, width: 3, strokeAlign: BorderSide.strokeAlignOutside) : null,
          ),
          child: Icon(state == 2 ? Icons.check_rounded : icon, size: 18, color: state == 0 ? muted : Colors.white),
        ),
        const SizedBox(height: 6),
        Text(label,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: TextStyle(color: state == 0 ? muted : ink, fontSize: 10, height: 1.15, fontWeight: state == 1 ? FontWeight.w800 : FontWeight.w600)),
      ]),
    );
  }
}

class _LiveDot extends StatefulWidget {
  const _LiveDot();
  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: .35, end: 1.0).animate(_c),
        child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF3DDC84), shape: BoxShape.circle)),
      );
}

/// The rider, the customer's pin and the laundry on a map, framed to fit.
class TrackMap extends StatelessWidget {
  const TrackMap({super.key, required this.track, this.tileProvider});
  final Track track;

  /// Tests pass pictures from disk.
  final TileProvider? tileProvider;

  /// Used where no [tileProvider] is given, in tests and screenshots without network.
  @visibleForTesting
  static TileProvider? testTiles;

  @override
  Widget build(BuildContext context) {
    final t = track;
    final points = [?t.rider?.latLng, ?t.home?.latLng, if (t.rider == null || t.home == null) ?t.shop?.latLng];
    if (points.isEmpty) return const SizedBox.shrink();
    final route = t.rider != null && t.home != null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 240,
        child: FlutterMap(
          key: ValueKey('${t.rider?.lat},${t.rider?.lng},${t.home?.lat}'),
          options: MapOptions(
            initialCenter: points.first,
            initialZoom: 15.5,
            initialCameraFit: points.length == 1 ? null : CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.fromLTRB(56, 84, 56, 48), maxZoom: 16.5),
            // No one-finger drag: the page scrolls past the map. Two fingers zoom it.
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom),
          ),
          children: [
            TileLayer(urlTemplate: mapTileUrl, userAgentPackageName: 'com.elaundrysewa.elaundry_sewa', tileProvider: tileProvider ?? testTiles),
            if (route)
              PolylineLayer(polylines: [
                Polyline(points: [t.rider!.latLng, t.home!.latLng], color: midnight.withValues(alpha: .75), strokeWidth: 4, pattern: StrokePattern.dashed(segments: const [10, 8])),
              ]),
            MarkerLayer(markers: [
              if (t.shop != null && !route) Marker(point: t.shop!.latLng, width: 44, height: 44, child: const _Pin(icon: Icons.local_laundry_service_rounded, color: deepGold)),
              if (t.home != null) Marker(point: t.home!.latLng, width: 44, height: 44, child: const _Pin(icon: Icons.home_rounded, color: Color(0xFFC0255B))),
              if (t.rider != null)
                Marker(
                  point: t.rider!.latLng,
                  width: 52,
                  height: 52,
                  child: Container(
                    decoration: BoxDecoration(color: midnight, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3), boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 3))]),
                    child: const Icon(Icons.delivery_dining_rounded, color: champagne, size: 26),
                  ),
                ),
            ]),
            // Map data credit, which the tile service's terms ask for.
            Align(
              alignment: Alignment.bottomRight,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: const Color(0xCCFFFFFF),
                child: const Text(mapAttribution, style: TextStyle(fontSize: 10, color: ink)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3), boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))]),
        child: Icon(icon, color: Colors.white, size: 20),
      );
}

/// How long ago the rider's phone last sent its place.
String seenAgo(DateTime at) {
  final s = math.max(0, DateTime.now().difference(at).inSeconds);
  return s < 15 ? 'just now' : s < 60 ? '${s}s ago' : '${s ~/ 60} min ago';
}

/// The delivery PIN as four boxes, Zepto style.
class PinBoxes extends StatelessWidget {
  const PinBoxes(this.pin, {super.key});
  final String pin;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final d in pin.split(''))
          Container(
            width: 34,
            height: 40,
            margin: const EdgeInsets.only(left: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9), border: Border.all(color: const Color(0xFFE4C688), width: 1.4)),
            child: Text(d, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ink)),
          ),
      ]);
}
