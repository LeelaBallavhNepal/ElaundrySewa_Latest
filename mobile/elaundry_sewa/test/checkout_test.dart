import 'dart:convert';

import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/screens/checkout.dart';
import 'package:elaundry_sewa/state.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final catalog = {
  'shop': {'id': 'a', 'name': 'Fresh Fold Express'},
  'items': [
    {'id': 's', 'name': 'Shirt', 'category': 'Men', 'price': 45, 'service': 'Wash & clean'},
  ],
  'preferences': ['Fold, do not hang'],
  'platformFee': 5,
  'deliveryFee': 20,
  'turnaroundHours': 24,
};

// Tomorrow's pickups at 9 and 11; deliveries the day after at 9 and 11, and the day after that.
final day = DateTime.now().add(const Duration(days: 1));
Json slot(int days, int hour) {
  final from = DateTime(day.year, day.month, day.day + days, hour);
  return {'from': from.toIso8601String(), 'to': from.add(const Duration(hours: 2)).toIso8601String()};
}

// In a file of its own: the app's one connection to the server is made on first use, here inside the pretend server.
void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('checkout picks the earliest delivery after the pickup and keeps the optional extras folded away', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = MockClient((request) async {
      final body = switch (request.url.path.replaceFirst(RegExp('.*/api/mobile/'), '')) {
        'addresses' => [
          {'id': 'h', 'label': 'Home', 'street': '1 MG Marg', 'city': 'Gangtok', 'state': 'Sikkim', 'pincode': '737101', 'contactPhone': '9800000000'},
        ],
        'slots' => {
          'pickup': [slot(0, 9), slot(0, 11)],
          'delivery': [slot(1, 9), slot(1, 11), slot(2, 9)],
          'now': null,
        },
        'wallet' => {
          'on': false,
          'balance': 0,
          'coinsPerRupee': 10,
          'maxDiscountPercent': 0,
          'coinsPer100Rupees': 0,
          'coinsPerAd': 0,
          'prizes': <int>[],
          'canSpin': false,
          'adsLeft': 0,
          'entries': <Object>[],
        },
        _ => catalog,
      };
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    cart
      ..catalog = Catalog.fromJson(catalog)
      ..add(Catalog.fromJson(catalog).items.single, 2, photo: '/shirts.jpg');
    addTearDown(cart.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const CheckoutScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Book pickup'), findsOneWidget);
      expect(find.text('Choose a pickup time'), findsOneWidget, reason: 'the address is chosen already');
      expect(find.text('Care preferences'), findsNothing, reason: 'optional, so folded away');

      // The 11 am pickup is 24 hours from a delivery at 1 pm at the earliest, so the 11 am delivery the next day is too soon.
      await tester.tap(find.text(Slot.fromJson(slot(0, 11)).time));
      await tester.pumpAndSettle();
      expect(find.textContaining('Place order'), findsOneWidget, reason: 'the earliest delivery is picked for the customer');
      final picked = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).where((c) => c.selected && c.selectedColor == brandYellow).toList();
      expect(picked, hasLength(2), reason: 'a pickup and a delivery');

      await tester.scrollUntilVisible(find.text('Care and instructions'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Care and instructions'));
      await tester.pumpAndSettle();
      expect(find.text('Care preferences'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }, () => server);
  });
}
