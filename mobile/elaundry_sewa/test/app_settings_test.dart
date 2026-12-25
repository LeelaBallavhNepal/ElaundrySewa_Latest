import 'dart:convert';

import 'package:elaundry_sewa/app_config.dart';
import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/screens/app_settings_admin.dart';
import 'package:elaundry_sewa/screens/order_detail.dart';
import 'package:elaundry_sewa/screens/sign_in.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// What the app posted, by path.
final posted = <String, Map<String, dynamic>>{};

final server = MockClient((request) async {
  final path = request.url.path.replaceFirst('/api/mobile/', '');
  if (request.method == 'POST') {
    posted[path] = jsonDecode(request.body);
    return json(path == 'admin/app-settings' ? posted[path]! : {});
  }
  return switch (path) {
    'admin/app-settings' => json({'supportEmail': 'help@elaundry.test', 'supportPhone': null, 'adRewardedAndroid': 'test'}),
    'admin/heard-from' => json([
      {
        'who': 'customers',
        'sources': [
          {'key': 'pamphlet', 'label': 'Pamphlet or poster', 'total': 4, 'last30': 3},
          {'key': 'friend', 'label': 'A friend or family', 'total': 9, 'last30': 2},
        ],
        'notAsked': 12,
      },
      {'who': 'laundries', 'sources': <Object>[], 'notAsked': 0},
    ]),
    _ => json({'message': 'Not found'}, 404),
  };
});

Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await http.runWithClient(() async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: screen));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }, () => server);
}

void main() {
  test('support and ad units from the admin replace the built-in ones', () {
    final config = AppConfig();
    expect(config.hasSupport, isFalse);
    config.apply({
      'supportEmail': 'help@elaundry.test',
      'supportPhone': null,
      'ads': {
        'rewarded': {'android': 'test', 'ios': null},
        'banner': {'android': null, 'ios': null},
      },
    });
    expect(config.supportEmail, 'help@elaundry.test');
    expect(config.hasSupport, isTrue);
    expect(config.bannerAd, isNull);
  });

  testWidgets('the admin saves the support contact and checks ad unit ids', (tester) async {
    await pumpScreen(tester, const AppSettingsAdminScreen());
    expect(find.text('help@elaundry.test'), findsOneWidget);
    expect(find.text('Scan clothes from a photo'), findsOneWidget);
    await tester.tap(find.text('Scan clothes from a photo'));
    await tester.pump();

    await tester.scrollUntilVisible(find.widgetWithText(TextFormField, 'Home banner, Android'), 300, scrollable: find.byType(Scrollable).first);
    await tester.enterText(find.widgetWithText(TextFormField, 'Home banner, Android'), 'my-banner');
    await http.runWithClient(() async {
      await tester.scrollUntilVisible(find.text('Save'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Save'));
      await tester.pump();
    }, () => server);
    expect(find.textContaining('ca-app-pub-1234567890123456/1234567890'), findsOneWidget);
    expect(posted['admin/app-settings'], isNull);

    await tester.enterText(find.widgetWithText(TextFormField, 'Home banner, Android'), 'ca-app-pub-1234567890123456/1234567890');
    await tester.enterText(find.widgetWithText(TextFormField, 'Support phone'), '+91 98200 00000');
    await http.runWithClient(() async {
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
    }, () => server);
    expect(posted['admin/app-settings']!['adBannerAndroid'], 'ca-app-pub-1234567890123456/1234567890');
    expect(posted['admin/app-settings']!['supportPhone'], '+91 98200 00000');
    expect(posted['admin/app-settings']!['adRewardedAndroid'], 'test');
    expect(posted['admin/app-settings']!['photoScan'], isTrue, reason: 'the switch was turned on');
  });

  testWidgets('sign-up sources list each answer with the most first', (tester) async {
    await pumpScreen(tester, const HeardFromScreen());
    expect(tester.takeException(), isNull);
    expect(find.text('Customers'), findsOneWidget);
    expect(find.text('Laundries'), findsOneWidget);
    expect(tester.getTopLeft(find.text('A friend or family')).dy, lessThan(tester.getTopLeft(find.text('Pamphlet or poster')).dy));
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('rating an order sends garment care, speed and service', (tester) async {
    final order = Order.fromJson({
      'id': 'o1',
      'number': 'ELS-1',
      'status': 'Delivered',
      'amount': 200,
      'paymentMethod': 'Cash',
      'pieces': 2,
      'canRate': true,
      'shop': 'Test Laundry',
      'items': <Object>[],
      'preferences': <Object>[],
    });
    await http.runWithClient(() async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(onPressed: () => rateOrder(context, order), child: const Text('open')),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Garment care'), findsNothing);
      await tester.tap(find.byTooltip('4 stars'));
      await tester.pump();
      expect(find.text('Garment care'), findsOneWidget);
      await tester.tap(find.byTooltip('Speed: 2 stars'));
      await tester.pump();
      await tester.tap(find.text('Submit review'));
      await tester.pump(const Duration(milliseconds: 50));
    }, () => server);
    expect(posted['orders/o1/rating'], containsPair('stars', 4));
    expect(posted['orders/o1/rating'], containsPair('care', 4));
    expect(posted['orders/o1/rating'], containsPair('speed', 2));
    expect(posted['orders/o1/rating'], containsPair('service', 4));
  });

  test('sign-up answers match the ones the server accepts', () {
    expect(heardFromChoices.keys, ['pamphlet', 'friend', 'whatsapp', 'social', 'google', 'laundry', 'society', 'other']);
  });
}
