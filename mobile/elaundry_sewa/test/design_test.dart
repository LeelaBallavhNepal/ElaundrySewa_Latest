import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/prices.dart';
import 'package:elaundry_sewa/screens/customer_home.dart';
import 'package:elaundry_sewa/screens/deals.dart';
import 'package:elaundry_sewa/screens/landing.dart';
import 'package:elaundry_sewa/state.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(412 * 3, 915 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('the loader shows the brand while the app starts', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const BrandLoader()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.text('Doorstep laundry, done right'), findsOneWidget);
  });

  testWidgets('the landing page leads to sign up, sign in and partner sign up', (tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const LandingScreen()));

    await tester.ensureVisible(find.text('Get started'));
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('I have an account'));
    await tester.tap(find.text('I have an account'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Run a laundry? Join as a partner'));
    await tester.tap(find.text('Run a laundry? Join as a partner'));
    await tester.pumpAndSettle();
    expect(find.textContaining('We approve each servicer'), findsOneWidget);
  });

  testWidgets('a service tile shows its lowest price', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: Scaffold(body: Center(child: SizedBox(width: 90, child: ServiceTile(name: 'Dry clean', from: 120, colour: tileColours.first, onTap: () => tapped = true)))),
    ));
    expect(find.text('from ₹120'), findsOneWidget);
    await tester.tap(find.byType(ServiceTile));
    expect(tapped, isTrue);
  });

  testWidgets('a deal card shows the saving, the price and what others charge', (tester) async {
    final deal = Deal.fromJson({
      'name': 'Saree',
      'service': 'Dry clean',
      'shop': {'id': 'a', 'name': 'Shop a', 'price': 150, 'ratings': 3},
      'average': 250,
      'savePercent': 40,
    });
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: Scaffold(body: Center(child: DealCard(deal, onTap: () {})))));
    expect(find.text('Save 40%'), findsOneWidget);
    expect(find.text('₹150'), findsOneWidget);
    expect(find.text('₹250'), findsOneWidget);
    expect(find.text('VIEW'), findsOneWidget);
    expect(find.text('at Shop a'), findsOneWidget);
  });

  testWidgets('the cart bar shows pieces and the subtotal', (tester) async {
    const shirt = CatalogItem(id: 's', name: 'Shirt', category: 'Men', price: 45, service: 'Wash & clean');
    cart.add(shirt, 3);
    addTearDown(cart.reset);
    var opened = false;
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: Scaffold(body: CartBar(onTap: () => opened = true))));
    expect(find.text('3 items · ${rupees(135)}'), findsOneWidget);
    await tester.tap(find.text('View cart'));
    expect(opened, isTrue);
  });
}
