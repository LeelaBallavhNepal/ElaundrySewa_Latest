import 'dart:convert';

import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/razorpay.dart';
import 'package:elaundry_sewa/screens/order_detail.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Json order(String status, {bool canPay = false}) => {
  'id': 'o1',
  'number': 'ELS-823035',
  'status': status,
  'amount': 343,
  'paymentMethod': 'Paid online',
  'pieces': 3,
  'items': [],
  'preferences': [],
  'canPay': canPay,
};

// In a file of its own: the app's one connection to the server is made on first use, here inside the pretend server.
void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets("Pay now opens Razorpay's checkout inside the app and then asks the server", (tester) async {
    Json? opened;
    payInApp = (checkout) async {
      opened = checkout;
      return const CheckoutResult(CheckoutEnd.paid);
    };
    addTearDown(() => payInApp = (_) async => const CheckoutResult(CheckoutEnd.cancelled));
    var checks = 0;
    final server = MockClient((request) async {
      final path = request.url.path;
      Object body = {'message': 'Not found'};
      var status = 404;
      if (path.endsWith('/orders/o1/pay')) {
        status = 200;
        body = {
          'checkout': {
            'key': 'rzp_test_x',
            'order': 'order_1',
            'amount': 34300,
            'prefill': {'contact': '+917012345678'},
          },
        };
      } else if (path.endsWith('/orders/o1/pay/check')) {
        status = 200;
        checks++;
        body = checks == 1 ? order('ConfirmOrder', canPay: true) : order('Confirmed');
      }
      return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: OrderDetailScreen(order: Order.fromJson(order('ConfirmOrder', canPay: true))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Pay now'), findsOneWidget);
      await tester.tap(find.textContaining('Pay now'));
      await tester.pumpAndSettle();
      expect(opened?['order'], 'order_1');
      expect(find.text('Payment received. Your order is on its way to the laundry.'), findsOneWidget);
      expect(find.textContaining('Pay now'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }, () => server);
  });
}
