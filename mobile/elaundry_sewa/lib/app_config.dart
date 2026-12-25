import 'dart:io';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'state.dart';

/// Settings an admin sets in the app (Home, App settings), read when the app starts: the support contact and the
/// AdMob ad units, and whether customers can scan a photo of their clothes. Until they arrive, or if the server can't be reached, the values the app was built with are used.
class AppConfig extends ChangeNotifier {
  String _supportEmail = const String.fromEnvironment('SUPPORT_EMAIL');
  String _supportPhone = const String.fromEnvironment('SUPPORT_PHONE');
  String? _rewarded, _banner;
  bool _photoScan = false;

  String get supportEmail => _supportEmail;
  String get supportPhone => _supportPhone;
  bool get hasSupport => _supportEmail.isNotEmpty || _supportPhone.isNotEmpty;

  /// This phone's ad unit from the admin, "test", or null when the admin set none.
  String? get rewardedAd => _rewarded;
  String? get bannerAd => _banner;

  /// Customers can scan a photo of their clothes. Off, the admin's default, they pick them from the price list.
  bool get photoScan => _photoScan;

  Future<void> load() async {
    try {
      apply(await api.get('app-config'));
    } on ApiException {
      // Keep what the app was built with.
    }
  }

  @visibleForTesting
  void apply(Map<String, dynamic> j) {
    final platform = kIsWeb
        ? null
        : (Platform.isAndroid
              ? 'android'
              : Platform.isIOS
              ? 'ios'
              : null);
    String? unit(String kind) => platform == null ? null : j['ads']?[kind]?[platform] as String?;
    _supportEmail = j['supportEmail'] ?? const String.fromEnvironment('SUPPORT_EMAIL');
    _supportPhone = j['supportPhone'] ?? const String.fromEnvironment('SUPPORT_PHONE');
    _rewarded = unit('rewarded');
    _banner = unit('banner');
    _photoScan = j['photoScan'] ?? false;
    notifyListeners();
  }
}

final appConfig = AppConfig();
