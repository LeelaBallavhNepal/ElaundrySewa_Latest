import 'package:geolocator/geolocator.dart';

import 'api.dart';

/// Where the phone is. Sent only to find nearby laundries or to place a laundry's own shop.
class Place {
  const Place(this.lat, this.lng);
  final double lat, lng;

  /// Rounded to about 100 metres: enough to sort laundries by distance.
  String get query => 'lat=${lat.toStringAsFixed(3)}&lng=${lng.toStringAsFixed(3)}';

  /// Asks for permission if needed. Throws an [ApiException] with a message to show.
  static Future<Place> ask() async {
    var allowed = await Geolocator.checkPermission();
    if (allowed == LocationPermission.denied) allowed = await Geolocator.requestPermission();
    if (!_ok(allowed)) throw ApiException('Allow location for eLaundrySewa in your phone settings to use this.');
    if (!await Geolocator.isLocationServiceEnabled()) throw ApiException("Turn on your phone's location, then try again.");
    try {
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(timeLimit: Duration(seconds: 15)));
      return Place(p.latitude, p.longitude);
    } on Exception {
      throw ApiException("Couldn't find your location. Please try again.");
    }
  }

  /// Without asking anything: null unless the customer allowed it before.
  static Future<Place?> known() async {
    try {
      if (!_ok(await Geolocator.checkPermission())) return null;
      final last = await Geolocator.getLastKnownPosition();
      return last == null ? await ask() : Place(last.latitude, last.longitude);
    } on Exception {
      return null;
    }
  }

  static bool _ok(LocationPermission p) => p == LocationPermission.always || p == LocationPermission.whileInUse;
}
