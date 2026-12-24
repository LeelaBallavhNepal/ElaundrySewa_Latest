import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/screens/servicer.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Json trip(String status, {String payment = 'Cash', int donate = 0, bool atCounter = false}) => {
  'id': 'j1',
  'number': 'ELS-823035',
  'status': status,
  'amount': 343,
  'paymentMethod': payment,
  'pieces': 6,
  'items': [],
  'preferences': [],
  'area': 'Tadong, Gangtok',
  'address': {'id': 'a', 'street': 'House 12, Lower Tadong Road', 'landmark': 'Tadong Bazaar', 'city': 'Gangtok', 'state': 'Sikkim', 'pincode': '737102'},
  'customer': 'Mina Sharma',
  'phone': '70123 45678',
  'deliveryFrom': '2026-12-26T14:00:00',
  'deliveryTo': '2026-12-26T17:00:00',
  'donatePieces': donate,
  'atCounter': atCounter,
};

void main() {
  Future<void> show(WidgetTester tester, Order job) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TripCard(job: job, onShare: ({required announce}) async {}),
          ),
        ),
      ),
    );
  }

  test('only pickups and deliveries are trips; counter orders are not', () {
    expect(Order.fromJson(trip('ForPickup')).onTrip, isTrue);
    expect(Order.fromJson(trip('InDelivery')).onTrip, isTrue);
    expect(Order.fromJson(trip('Washing')).onTrip, isFalse);
    expect(Order.fromJson(trip('InDelivery', atCounter: true)).onTrip, isFalse);
  });

  testWidgets('a delivery shows where to go, a call and directions, the cash to collect and the PIN', (tester) async {
    await show(tester, Order.fromJson(trip('InDelivery')));
    expect(tester.takeException(), isNull);
    expect(find.text('DELIVERY'), findsOneWidget);
    expect(find.text('Mina Sharma'), findsOneWidget);
    expect(find.textContaining('Near Tadong Bazaar'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('Directions'), findsOneWidget);
    expect(find.text('Collect ₹343 in cash.'), findsOneWidget);
    expect(find.text('Hand over 6 pieces, then ask for their delivery PIN.'), findsOneWidget);
  });

  testWidgets('a delivery paid online has nothing to collect', (tester) async {
    await show(tester, Order.fromJson(trip('InDelivery', payment: 'Paid online')));
    expect(find.text('Paid online: nothing to collect.'), findsOneWidget);
    expect(find.textContaining('Collect'), findsNothing);
  });

  testWidgets('a pickup asks to count the pieces and mentions clothes given away', (tester) async {
    await show(tester, Order.fromJson(trip('ForPickup', donate: 5)));
    expect(find.text('PICKUP'), findsOneWidget);
    expect(find.text('Count 6 pieces with the customer before you take them.'), findsOneWidget);
    expect(find.text('They also give up to 5 old clothes away.'), findsOneWidget);
    expect(find.text("I'm on my way"), findsOneWidget);
  });

  test('directions go to the whole address in Google Maps', () {
    final to = TripCard.directions(Order.fromJson(trip('InDelivery')).address!);
    expect(to.host, 'www.google.com');
    expect(to.queryParameters['destination'], 'House 12, Lower Tadong Road, Tadong Bazaar, Gangtok, Sikkim 737102');
  });
}
