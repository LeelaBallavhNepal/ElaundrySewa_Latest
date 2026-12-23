import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/prices.dart';
import 'package:elaundry_sewa/screens/cart_bar.dart';
import 'package:elaundry_sewa/screens/deals.dart';
import 'package:elaundry_sewa/screens/landing.dart';
import 'package:elaundry_sewa/splash.dart';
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

  testWidgets('the splash covers the app until it has loaded and played its intro, then goes', (tester) async {
    phone(tester);
    Widget app(bool ready) => SplashGate(
      ready: ready,
      child: MaterialApp(home: Scaffold(body: Text(ready ? 'Home' : 'Starting'))),
    );
    await tester.pumpWidget(app(false));
    expect(find.byType(BrandLoader), findsOneWidget);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    await tester.pumpWidget(app(true));
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byType(BrandLoader), findsOneWidget, reason: 'it stays for the whole intro');
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(BrandLoader), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets("the loader starts from what Android's splash showed and plays its intro once that leaves", (tester) async {
    phone(tester);
    addTearDown(() => nativeSplashDrawn.value = null);
    final app = SplashGate(ready: true, child: MaterialApp(home: Scaffold(body: Text('Home'))));
    await tester.pumpWidget(app);
    await tester.pump(const Duration(milliseconds: 1200));
    // Android's splash leaves late, having shown just the mark (the app icon, as on OnePlus), 93 wide in the middle.
    nativeSplashDrawn.value = Rect.fromCenter(center: const Offset(206, 457.5), width: 93, height: 93);
    await tester.pump();
    final mark = tester.getRect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is BrandMarkPainter));
    expect(mark.width * .81, moreOrLessEquals(93, epsilon: .5), reason: 'the mark starts as big as Android drew it');
    expect(mark.center.dx, moreOrLessEquals(206, epsilon: .5));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(BrandLoader), findsOneWidget, reason: "the intro plays in full after Android's splash");
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(BrandLoader), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('when the app cannot start it says why and can try again', (tester) async {
    phone(tester);
    var tries = 0;
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: StartupProblem(message: "Can't reach eLaundrySewa.", onRetry: () => tries++)));
    expect(find.text("Can't reach eLaundrySewa."), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(tries, 1);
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
    expect(find.text('From'), findsOneWidget);
    expect(find.text('₹120'), findsOneWidget);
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
