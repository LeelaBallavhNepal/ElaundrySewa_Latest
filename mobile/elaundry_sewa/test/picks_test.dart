import 'package:elaundry_sewa/screens/shop_picks.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What GET /api/mobile/picks sends for a customer who washes shirts, before the Flipkart token is set.
Map<String, dynamic> sampleFeed({bool ads = false, bool live = false}) => {
      'label': 'Sponsored · Flipkart',
      'sample': false,
      'live': live,
      'look': {
        'title': 'Complete the look',
        'reason': 'Goes with your shirts',
        'items': [
          {'title': 'Formal trousers', 'text': 'See prices on Flipkart', 'art': 'trousers', 'link': 'https://dl.flipkart.com/dl/search?q=formal%20trousers&affid=x'},
          if (live)
            {'title': 'Leather belt', 'text': 'Brand', 'art': 'belt', 'link': 'https://dl.flipkart.com/dl/p/1?affid=x', 'price': 499, 'mrp': 999}
          else
            {'title': 'Leather belts', 'text': 'See prices on Flipkart', 'art': 'belt', 'link': 'https://dl.flipkart.com/dl/search?q=leather%20belt&affid=x'},
        ],
      },
      'combos': [
        {
          'id': 'office',
          'title': 'Office ready',
          'text': 'Shirt, trousers and formal shoes',
          'items': [
            {'title': 'Formal shirts', 'art': 'shirt', 'link': 'https://dl.flipkart.com/dl/search?q=men%20formal%20shirts&affid=x'},
            {'title': 'Formal trousers', 'art': 'trousers', 'link': 'https://dl.flipkart.com/dl/search?q=formal%20trousers&affid=x'},
            {'title': 'Formal shoes', 'art': 'shoe', 'link': 'https://dl.flipkart.com/dl/search?q=formal%20shoes&affid=x'},
          ],
        },
      ],
      'deals': [
        {'title': 'Winter jackets from top brands', 'text': 'Picked by eLaundry Sewa', 'art': 'jacket', 'link': 'https://dl.flipkart.com/dl/jackets?affid=x', 'offerId': 'abc'},
      ],
      'game': {
        'title': 'Relic Hunt: Last Hunter',
        'text': 'Hunt for lost relics in this adventure game by our friends.',
        'ios': 'https://apps.apple.com/in/app/relic-hunt-last-hunter/id6843889605',
        'android': 'https://apps.apple.com/in/app/relic-hunt-last-hunter/id6843889605',
        'store': 'App Store',
      },
      'ads': {'app': ads},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('picks are read from the server, with prices and the discount when Flipkart sends them', () {
    final feed = PicksFeed.fromJson(sampleFeed(live: true));
    expect(feed.look, hasLength(2));
    expect(feed.look.first.price, isNull);
    expect(feed.look[1].price, 499);
    expect(feed.look[1].percentOff, 50);
    expect(feed.combos.single.items, hasLength(3));
    expect(feed.deals.single.offerId, 'abc');
    expect(feed.game!.title, 'Relic Hunt: Last Hunter');
    expect(feed.isEmpty, isFalse);
  });

  test('switched-off sections come back empty and hide', () {
    final feed = PicksFeed.fromJson({'label': 'Sponsored · Flipkart', 'look': null, 'combos': [], 'deals': [], 'game': null, 'ads': {'app': false}});
    expect(feed.isEmpty, isTrue);
  });

  testWidgets('the home page shows the look, combos, deals and the game, each marked as sponsored', (tester) async {
    tester.view.physicalSize = const Size(412 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    picks.value = PicksFeed.fromJson(sampleFeed());
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const Scaffold(body: SingleChildScrollView(child: ShopPicks()))));
    await tester.pump();

    expect(find.text('Complete the look'), findsOneWidget);
    expect(find.text('Goes with your shirts'), findsOneWidget);
    expect(find.text('Outfit combos'), findsOneWidget);
    expect(find.text('New deals'), findsOneWidget);
    expect(find.text('Sponsored · Flipkart'), findsNWidgets(3));
    expect(find.textContaining('we may earn a commission'), findsOneWidget);
    expect(find.text('Relic Hunt: Last Hunter'), findsOneWidget);
    expect(find.text('Play'), findsOneWidget);

    // A combo opens its pieces, each a link to Flipkart.
    await tester.tap(find.text('Office ready'));
    await tester.pumpAndSettle();
    expect(find.text('Formal shoes'), findsOneWidget);
    expect(find.textContaining('We may earn a commission'), findsOneWidget);
  });

  testWidgets('no ad shows unless the admin has app ads on and the app is built with an ad unit', (tester) async {
    picks.value = PicksFeed.fromJson(sampleFeed(ads: true));
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const Scaffold(body: HomeAd())));
    // Tests are built without ADMOB_BANNER_ID, so there is nothing to show.
    expect(find.text('Ad'), findsNothing);
  });
}
