import 'dart:convert';

import 'package:elaundry_sewa/screens/dashboard.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

/// What the server sends for a laundry's Home.
Map<String, dynamic> laundryHome({Object? lateOrder, String? logo}) => {
  'name': 'Test Laundry',
  'area': 'Bandra West, Mumbai',
  'logo': logo,
  'open': true,
  'newOrders': 2,
  'dueToday': 0,
  'pickupsToday': 1,
  'late': lateOrder == null ? 0 : 1,
  'lateOrder': lateOrder,
  'finishedToday': 3,
  'earnedToday': 325,
  'earnedMonth': 4200,
  'steps': {'placed': 0, 'pickup': 3, 'cleaning': 5, 'ready': 4, 'delivery': 2},
  'wallet': {'on': true, 'balance': 0, 'canTakeOrders': true, 'hasPayout': false, 'withdrawing': null, 'ordersLeft': null},
  'rewards': {'balance': 40, 'canSpin': true, 'coinsPerAd': 5, 'adsLeft': 3},
  'comingSoon': [
    {'id': 'supplies', 'name': 'Wholesale supplies'},
  ],
  'asked': <String>[],
};

void main() {
  testWidgets('the laundry Home shows earnings, the overdue alert, the pipeline and actions', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final client = MockClient(
      (request) async => request.url.path.endsWith('shop/dashboard')
          ? http.Response(
              jsonEncode(laundryHome(lateOrder: {'number': 'ELS-34C7D', 'hours': 2}, logo: '/shop-logos/1.png')),
              200,
              headers: {'content-type': 'application/json'},
            )
          : http.Response('{}', 404, headers: {'content-type': 'application/json'}),
    );
    await http.runWithClient(() async {
      void nothing() {}
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: LaundryDashboard(openNew: nothing, openJobs: nothing, openShop: nothing, walkIn: nothing, scanTag: nothing),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
    }, () => client);
    expect(tester.takeException(), isNull);
    expect(find.text('Hello, Test Laundry'), findsOneWidget);
    expect(find.text('₹325'), findsOneWidget);
    expect(find.text('Overdue order!'), findsOneWidget);
    expect(find.text('Order #ELS-34C7D is 2 hours overdue.'), findsOneWidget);
    expect(find.text('Cleaning'), findsOneWidget);
  });
}
