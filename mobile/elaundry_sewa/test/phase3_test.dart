import 'package:elaundry_sewa/activity.dart';
import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/prices.dart';
import 'package:elaundry_sewa/screens/deals.dart';
import 'package:elaundry_sewa/screens/premium.dart';
import 'package:elaundry_sewa/state.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Offer product(String id, String goesWith) => Offer.fromJson({
      'id': id,
      'kind': 'Product',
      'title': 'Product $id',
      'goesWith': goesWith,
      'link': 'https://example.com/$id',
      'active': true,
      'opened': 0,
    });

Json shopPrice(String id, double price, {double? rating}) => {'id': id, 'name': 'Shop $id', 'price': price, 'rating': rating, 'ratings': 3};

final priceJson = <String, dynamic>{
  'services': [
    {'name': 'Wash & clean', 'from': 20, 'items': 2},
    {'name': 'Dry clean', 'from': 150, 'items': 1},
  ],
  'deals': [
    {'name': 'Saree', 'service': 'Dry clean', 'shop': shopPrice('a', 150), 'average': 250, 'savePercent': 40},
  ],
  'items': [
    {'name': 'Shirt', 'category': 'Men', 'service': 'Wash & clean', 'low': 20, 'high': 30, 'average': 25, 'shops': [shopPrice('a', 20), shopPrice('b', 30)]},
    {'name': 'Bedsheet', 'category': 'Home', 'service': 'Wash & clean', 'low': 60, 'high': 60, 'average': 60, 'shops': [shopPrice('b', 60)]},
    {'name': 'Saree', 'category': 'Women', 'service': 'Dry clean', 'low': 150, 'high': 250, 'average': 200, 'shops': [shopPrice('a', 150), shopPrice('b', 250)]},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('suggestions put products for scanned and searched clothes first', () {
    final products = [product('1', 'jeans, denim'), product('2', 'saree, silk'), product('3', 'shoes')];
    final activity = Activity()
      ..addClothes('Silk Saree', 3, 'Dry clean')
      ..searched('shoe cleaning');
    final ranked = suggest(products, activity);
    expect(ranked.map((s) => s.offer.id), ['2', '3', '1']);
    expect(ranked.first.reason, 'For your Saree');
    expect(ranked.last.reason, isNull);
  });

  test('with no activity, the server order stays', () {
    final products = [product('1', 'jeans'), product('2', 'saree')];
    expect(suggest(products, Activity()).map((s) => s.offer.id), ['1', '2']);
  });

  test('activity is saved on the phone and read back', () async {
    final a = Activity()
      ..addClothes('Shirt', 2, 'Wash & clean')
      ..openedShop(Shop.fromJson({'id': 'x', 'name': 'Sparkle'}));
    await Future<void>.delayed(Duration.zero);
    final b = await Activity.load();
    expect(b.clothes, {'shirt': 2});
    expect(b.services, {'Wash & clean': 1});
    expect(b.favouriteShop, 'x');
    expect(b.shopNames['x'], 'Sparkle');
    expect(a.isEmpty, isFalse);
  });

  test('cart additions go into the activity log', () {
    final activity = Activity();
    final watcher = CartWatcher(activity);
    const shirt = CatalogItem(id: 's', name: 'Shirt', category: 'Men', price: 45, service: 'Wash & clean');
    cart
      ..add(shirt, 2)
      ..add(shirt, 1)
      ..setCount(shirt, 1);
    expect(activity.clothes, {'shirt': 3});
    watcher.dispose();
    cart.reset();
  });

  test('services the customer uses most come first', () {
    final activity = Activity()
      ..addClothes('Shirt', 1, 'Iron only')
      ..addClothes('Pant', 1, 'Iron only');
    expect(byUse(['Wash & clean', 'Dry clean', 'Iron only'], (s) => s, activity), ['Iron only', 'Wash & clean', 'Dry clean']);
  });

  test('price list search matches every word in name, category or service', () {
    final prices = PriceList.fromJson(priceJson);
    expect(prices.find('').length, 3);
    expect(prices.find('saree dry').map((r) => r.name), ['Saree']);
    expect(prices.find('', service: 'Wash & clean').map((r) => r.name), ['Shirt', 'Bedsheet']);
    expect(prices.find('home').map((r) => r.name), ['Bedsheet']);
    expect(prices.deals.single.savePercent, 40);
  });

  testWidgets('deals tab shows best deals and compares prices', (tester) async {
    final prices = ValueNotifier<PriceList?>(PriceList.fromJson(priceJson));
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: DealsTab(prices: prices, openCart: () {})));
    await tester.pump();
    expect(find.text('Best deals'), findsOneWidget);
    expect(find.text('Save 40%'), findsOneWidget);
    // The lowest price, with the usual one struck through.
    await tester.scrollUntilVisible(find.text('Wash & clean · 2 laundries'), 200, scrollable: find.byType(Scrollable).first);
    expect((find.text('₹20').evaluate().isNotEmpty, find.text('₹25').evaluate().isNotEmpty), (true, true));
    await tester.ensureVisible(find.text('Shirt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shirt'));
    await tester.pumpAndSettle();
    expect(find.text('Lowest'), findsOneWidget);
    expect(find.text('Shop a'), findsOneWidget);
  });

  testWidgets('premium page lists its benefits', (tester) async {
    // A phone-sized screen, so the benefits are built without scrolling.
    tester.view.physicalSize = const Size(1200, 2700);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PremiumScreen()));
    expect(find.text('BENEFITS'), findsOneWidget);
    expect(find.text(premiumBenefits.first.$2), findsOneWidget);
  });
}
