import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import 'app_config.dart';

/// The AdMob rewarded ad unit for "Watch and earn".
/// Build with --dart-define=ADMOB_REWARDED_ID=ca-app-pub-.../... for real ads,
/// or ADMOB_REWARDED_ID=test for Google's test ads. Left empty, the app shows the admin's own ads only.
const _rewardedId = String.fromEnvironment('ADMOB_REWARDED_ID');

/// Google's public test units, which never pay out.
const _testIds = {'android': 'ca-app-pub-3940256099942544/5224354917', 'ios': 'ca-app-pub-3940256099942544/1712485313'};

/// The ad unit the admin set in the app (Home, Support and ads) wins over the one the app was built with.
/// "test" means Google's test ads.
String? _unit(String? fromAdmin, String built, Map<String, String> tests) {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return null;
  final id = fromAdmin ?? (built.isEmpty ? null : built);
  if (id == null) return null;
  return id == 'test' ? tests[Platform.isAndroid ? 'android' : 'ios'] : id;
}

String? get rewardedUnit => _unit(appConfig.rewardedAd, _rewardedId, _testIds);

/// The AdMob banner unit shown between sections of the home page.
/// Build with --dart-define=ADMOB_BANNER_ID=ca-app-pub-.../... for real ads, or ADMOB_BANNER_ID=test for Google's
/// test ads. Left empty, no banner is shown. The admin can also turn banners off in the app.
const _bannerId = String.fromEnvironment('ADMOB_BANNER_ID');

/// Google's public test units for adaptive banners, which never pay out.
const _testBannerIds = {'android': 'ca-app-pub-3940256099942544/9214589741', 'ios': 'ca-app-pub-3940256099942544/2435281174'};

String? get bannerUnit => _unit(appConfig.bannerAd, _bannerId, _testBannerIds);

Future<bool>? _ready;

/// Asks for consent where the law needs it (Google's consent form, set up in AdMob under Privacy & messaging),
/// then starts AdMob. False when ads may not be requested. Runs once per app start.
Future<bool> _start() => _ready ??= () async {
  final updated = Completer<void>();
  void done([_]) {
    if (!updated.isCompleted) updated.complete();
  }

  ConsentInformation.instance.requestConsentInfoUpdate(ConsentRequestParameters(), () => ConsentForm.loadAndShowConsentFormIfRequired(done), done);
  await updated.future.timeout(const Duration(seconds: 30), onTimeout: () {});
  if (!await ConsentInformation.instance.canRequestAds()) return false;
  await MobileAds.instance.initialize();
  return true;
}();

/// True when the customer must be able to change their ad consent (in the EEA and UK).
Future<bool> adChoicesNeeded() async {
  if (bannerUnit == null && rewardedUnit == null) return false;
  await _start();
  return await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() == PrivacyOptionsRequirementStatus.required;
}

Future<void> showAdChoices() => ConsentForm.showPrivacyOptionsForm((_) {});

/// One AdMob banner, marked as an ad, sized to the page's width. Shows nothing until an ad has loaded,
/// so the page never jumps around an empty box. Never put this on cart, checkout or payment pages.
class AdBanner extends StatefulWidget {
  const AdBanner({super.key});

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  BannerAd? _ad;
  AdSize? _size;
  int? _width;

  Future<void> _load(int width) async {
    final unit = bannerUnit;
    if (unit == null || width == _width) return;
    _width = width;
    if (!await _start() || !mounted) return;
    final ad = BannerAd(
      adUnitId: unit,
      size: AdSize.getCurrentOrientationInlineAdaptiveBannerAdSize(width),
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) async {
          final size = await (ad as BannerAd).getPlatformAdSize();
          if (!mounted || size == null) return ad.dispose();
          setState(() => _size = size);
        },
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    );
    _ad?.dispose();
    _ad = ad;
    await ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  // Built again when the admin's ad units arrive.
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: appConfig, builder: (context, _) => _banner());

  Widget _banner() {
    if (bannerUnit == null) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) {
        _load(box.maxWidth.truncate());
        final ad = _ad, size = _size;
        if (ad == null || size == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text('Ad', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF5D6B7E))),
            ),
            SizedBox(width: size.width.toDouble(), height: size.height.toDouble(), child: AdWidget(ad: ad)),
          ],
        );
      },
    );
  }
}

/// Shows one AdMob rewarded ad. True when the customer watched it to the end,
/// false when it was closed early, and null when no ad could be shown.
Future<bool?> showRewardedAd() async {
  final unit = rewardedUnit;
  if (unit == null) return null;
  if (!await _start()) return null;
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
