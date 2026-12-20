import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// The AdMob rewarded ad unit for "Watch and earn".
/// Build with --dart-define=ADMOB_REWARDED_ID=ca-app-pub-.../... for real ads,
/// or ADMOB_REWARDED_ID=test for Google's test ads. Left empty, the app shows the admin's own ads only.
const _rewardedId = String.fromEnvironment('ADMOB_REWARDED_ID');

/// Google's public test units, which never pay out.
const _testIds = {'android': 'ca-app-pub-3940256099942544/5224354917', 'ios': 'ca-app-pub-3940256099942544/1712485313'};

String? get rewardedUnit {
  if (_rewardedId.isEmpty || kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return null;
  return _rewardedId == 'test' ? _testIds[Platform.isAndroid ? 'android' : 'ios'] : _rewardedId;
}

bool _started = false;

/// Shows one AdMob rewarded ad. True when the customer watched it to the end,
/// false when it was closed early, and null when no ad could be shown.
Future<bool?> showRewardedAd() async {
  final unit = rewardedUnit;
  if (unit == null) return null;
  if (!_started) {
    await MobileAds.instance.initialize();
    _started = true;
  }
  final loaded = Completer<RewardedAd?>();
  await RewardedAd.load(
    adUnitId: unit,
    request: const AdRequest(),
    rewardedAdLoadCallback: RewardedAdLoadCallback(onAdLoaded: loaded.complete, onAdFailedToLoad: (_) => loaded.complete(null)),
  );
  final ad = await loaded.future.timeout(const Duration(seconds: 20), onTimeout: () => null);
  if (ad == null) return null;
  final closed = Completer<void>();
  var earned = false;
  ad.fullScreenContentCallback = FullScreenContentCallback(
    onAdDismissedFullScreenContent: (ad) {
      ad.dispose();
      if (!closed.isCompleted) closed.complete();
    },
    onAdFailedToShowFullScreenContent: (ad, _) {
      ad.dispose();
      if (!closed.isCompleted) closed.complete();
    },
  );
  await ad.show(onUserEarnedReward: (_, _) => earned = true);
  await closed.future;
  return earned;
}
