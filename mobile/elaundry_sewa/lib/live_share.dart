import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'api.dart';
import 'place.dart';
import 'state.dart';

final liveShare = LiveShare();

/// Sends the rider's place to the server during one pickup or delivery trip, while the app is open.
/// It stops by itself when the trip ends, and the server refuses places outside a trip.
class LiveShare extends ChangeNotifier {
  String? orderId;
  StreamSubscription<Position>? _sub;
  Timer? _beat;
  Place? _last;

  bool sharing(String id) => orderId == id;

  /// [announce] tells the customer the rider has set off (pickup trips).
  Future<void> start(String id, {bool announce = false}) async {
    final here = await Place.ask(); // asks for permission; throws a message to show
    await stop();
    orderId = id;
    _last = here;
    final at = {'latitude': here.lat, 'longitude': here.lng};
    await (announce ? api.post('jobs/$id/on-the-way', at) : api.post('jobs/$id/location', at));
    notifyListeners();
    _sub = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 25)).listen(
      (p) => _send(Place(p.latitude, p.longitude), p.heading),
      onError: (_) {}, // the next point or the heartbeat tries again
    );
    // Standing still at a door still counts as live.
    _beat = Timer.periodic(const Duration(seconds: 20), (_) => _last == null ? null : _send(_last!, null));
  }

  Future<void> _send(Place p, double? heading) async {
    final id = orderId;
    if (id == null) return;
    _last = p;
    try {
      await api.post('jobs/$id/location', {'latitude': p.lat, 'longitude': p.lng, if (heading != null && heading >= 0) 'heading': heading});
    } on ApiException catch (e) {
      if (e.code == 'not-on-trip' || e.status == 404) await stop();
    }
  }

  Future<void> stop() async {
    _beat?.cancel();
    await _sub?.cancel();
    _sub = null;
    _beat = null;
    _last = null;
    if (orderId == null) return;
    orderId = null;
    notifyListeners();
  }

  /// Called when a job moves on: the trip it was sharing for has ended.
  void jobChanged(String id, String status) {
    if (orderId == id && status != 'ForPickup' && status != 'InDelivery') stop();
  }

  @visibleForTesting
  void pretend(String? id) {
    orderId = id;
    notifyListeners();
  }
}
