import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/prices.dart';
import 'package:elaundry_sewa/screens/home.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'phase3_test.dart' show priceJson;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  // A common phone and a small one: the page must lay out on both without overflowing.
  for (final (width, ratio) in [(1080.0, 2.6), (720.0, 2.0)]) {
    testWidgets('home shows the header, hero, services and best prices, ${(width / ratio).round()} wide', (tester) async {
      tester.view.physicalSize = Size(width, width * 2.2);
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      final feed = ValueNotifier<HomeFeed?>(
        HomeFeed.fromJson({
          'banners': [],
          'products': [],
          'apps': [],
          'near': [],
          'top': [],
          'notes': [],
          'rewards': {'on': true, 'balance': 251, 'canSpin': true, 'coinsPerAd': 5, 'adsLeft': 2},
        }),
      );
      final prices = ValueNotifier<PriceList?>(PriceList.fromJson(priceJson));
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: HomeTab(feed: feed, prices: prices, openCart: () {}, openAccount: () {}, openDeals: () {}),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('eLaundry Sewa'), findsOneWidget);
      expect(find.text('251'), findsOneWidget);
      expect(find.text('Book pickup'), findsOneWidget);
      expect(find.text('Our services'), findsOneWidget);
      expect(find.text('Best prices near you'), findsOneWidget);
      // Further down: the scan card, the clothes and the deals card.
      await tester.scrollUntilVisible(find.text('Local deals and offers'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Add clothes'), findsOneWidget, reason: 'photo scanning is off until an admin turns it on');
      expect(find.text('Browse by clothes'), findsOneWidget);
    });
  }
}
