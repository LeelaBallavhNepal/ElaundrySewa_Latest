import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/screens/admin.dart';
import 'package:elaundry_sewa/screens/checkout.dart';
import 'package:elaundry_sewa/screens/report.dart';
import 'package:elaundry_sewa/screens/shop.dart';
import 'package:elaundry_sewa/screens/tags.dart';
import 'package:elaundry_sewa/screens/sign_in.dart';
import 'package:elaundry_sewa/state.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const shirt = CatalogItem(id: 's', name: 'Shirt', category: 'Men', price: 45, service: 'Wash & clean');
const tie = CatalogItem(id: 't', name: 'Tie', category: 'Men', price: 20, service: 'Wash & clean');
const saree = CatalogItem(id: 'w', name: 'Saree', category: 'Women', price: 300, service: 'Wash & clean');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('cart adds up repeated scans per category', () {
    final cart = Cart()
      ..add(shirt, 2)
      ..add(saree, 1)
      ..add(shirt, 1)
      ..add(tie, 1);
    expect(cart.pieces, 5);
    expect(cart.subtotal, 3 * 45 + 20 + 300);
    expect(cart.byCategory.keys, ['Men', 'Women']);
    expect(cart.byCategory['Men']!.map((l) => l.count), [3, 1]);
    cart.setCount(shirt, 0);
    expect(cart.lines.containsKey('s'), isFalse);
    cart.add(tie, 500);
    expect(cart.lines['t']!.count, 99);
  });

  test('delivery slots respect the turnaround time', () {
    Slot at(int day, int hour) => Slot(DateTime(2026, 1, day, hour), DateTime(2026, 1, day, hour + 3));
    final open = Slot.deliverable([at(3, 8), at(3, 11), at(3, 14)], at(1, 8), const Duration(hours: 48));
    expect(open.map((s) => s.from.hour), [11, 14]);
  });

  test('order ids are valid v4 UUIDs', () {
    expect(newUuid(), matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(newUuid(), isNot(newUuid()));
  });

  testWidgets('sign in checks its fields and can switch to servicer sign-up', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const SignInScreen()));
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(find.text('Enter your email or phone number'), findsOneWidget);
    await tester.tap(find.text('New here? Create an account'));
    await tester.pump();
    await tester.tap(find.text('Servicer'));
    await tester.pump();
    expect(find.textContaining('We approve each servicer'), findsOneWidget);
  });

  test('report periods cover whole calendar months', () {
    final now = DateTime(2026, 3, 31, 15);
    expect(ReportPeriod.lastMonth.range(now), (DateTime(2026, 2), DateTime(2026, 2, 28)));
    expect(ReportPeriod.month.range(now), (DateTime(2026, 3), DateTime(2026, 3, 31)));
    expect(ReportPeriod.week.range(DateTime(2026, 1, 2)), (DateTime(2025, 12, 27), DateTime(2026, 1, 2)));
  });

  testWidgets('fees accept whole rupees and a margin of at most 50%', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: const Scaffold(body: FeesForm({'platformFee': 3.0, 'deliveryFee': 100.0, 'marginPercent': 0.0})),
    ));
    await tester.enterText(find.byType(TextFormField).at(0), '2.5');
    await tester.enterText(find.byType(TextFormField).at(2), '60');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter whole rupees, from 0 to 1000'), findsOneWidget);
    expect(find.text('Enter a number from 0 to 50'), findsOneWidget);
  });

  testWidgets('the report chart shows the value of the tapped bar', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: Scaffold(body: ReportChart(title: 'Sales', byDay: true, points: [(DateTime(2026, 1, 1), 100, 1), (DateTime(2026, 1, 2), 563, 2)])),
    ));
    final bars = find.descendant(of: find.byType(ReportChart), matching: find.byType(GestureDetector)).first;
    await tester.tapAt(tester.getTopRight(bars) + const Offset(-20, 60));
    await tester.pump();
    expect(find.text('2 Jan: ₹563, 2 orders'), findsOneWidget);
  });

  Json order({required String status, bool atCounter = false, int tags = 0}) => {
        'id': 'x', 'number': 'ELS-ABC123', 'status': status, 'amount': 363, 'paymentMethod': 'Cash', 'pieces': tags, 'items': [], 'preferences': [],
        'atCounter': atCounter,
        'tags': [for (var i = 1; i <= tags; i++) {'code': 'ABCDEFG$i', 'number': i, 'item': 'शर्ट Shirt', 'scanned': false}],
      };

  test('a counter order is collected at the laundry, not delivered', () {
    final ready = Order.fromJson(order(status: 'Ready', atCounter: true));
    expect(ready.nextAction, 'Hand over to customer');
    expect(ready.statusLabel, 'Ready to collect');
    expect(ready.steps.keys, isNot(contains('InDelivery')));
    expect(Order.fromJson(order(status: 'Ready')).nextAction, 'Start delivery');
  });

  test('tag sheet prints any number of labels and any script', () async {
    final pdf = await tagSheet(Order.fromJson(order(status: 'PickedUp', tags: 60)));
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    expect(RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(pdf)).length, greaterThan(1));
  });

  test('typed tag codes may have spaces, dashes and small letters', () => expect(CodeScanner.clean(' abcd-efg 2 '), 'ABCDEFG2'));

  testWidgets('an item needs a name, price, service and category', (tester) async {
    final shop = MyShop.fromJson({'id': 'x', 'name': 'Shop', 'open': true, 'items': []});
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: ItemForm(shop: shop)));
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Required'), findsNWidgets(3));
    expect(find.text('Enter a price from 1 to 100000'), findsOneWidget);
  });
}
