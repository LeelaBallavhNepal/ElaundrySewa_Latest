import 'package:elaundry_sewa/art.dart';
import 'package:elaundry_sewa/photos.dart';
import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/notifications.dart';
import 'package:elaundry_sewa/screens/cart_bar.dart';
import 'package:elaundry_sewa/screens/notifications.dart';
import 'package:elaundry_sewa/screens/offer_push.dart';
import 'package:elaundry_sewa/screens/track.dart';
import 'package:elaundry_sewa/state.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Json note({String title = 'Bubble bath time 🫧', String kind = 'order', String action = 'track', bool read = false}) => {
      'id': 'n1',
      'kind': kind,
      'title': title,
      'body': "Sam's Laundry is cleaning your 4 pieces now.",
      'orderId': 'o1',
      'action': action,
      'at': DateTime.now().toUtc().toIso8601String(),
      'read': read,
    };

Order order(String status, {String? pin = '4821'}) => Order.fromJson({
      'id': 'o1', 'number': 'ELS-ABC123', 'status': status, 'amount': 363, 'paymentMethod': 'Cash', 'pieces': 4, 'items': [], 'preferences': [],
      'deliveryPin': pin, 'shop': "Sam's Laundry",
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('a notification gets a picture from its emoji, and the list shows the title without it', () {
    expect(noteArt(AppNote.fromJson(note())), Art.bubbles);
    expect(noteArt(AppNote.fromJson(note(title: 'Out for delivery 🛵💨'))), Art.truck);
    expect(noteArt(AppNote.fromJson(note(title: 'Sparkle season ✨', kind: 'offer', action: 'deals'))), Art.gift);
    expect(plainTitle('Out for delivery 🛵💨'), 'Out for delivery');
    expect(plainTitle('⭐⭐⭐⭐⭐ from a customer'), 'from a customer');
  });

  testWidgets('a notification shows its words, how old it is, and where it leads', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: Scaffold(body: NoteTile(note: AppNote.fromJson(note()), onTap: () => tapped = true))));
    expect(find.text('Bubble bath time'), findsOneWidget);
    expect(find.text('now'), findsOneWidget);
    expect(find.text('Track order  ›'), findsOneWidget);
    await tester.tap(find.text('Bubble bath time'));
    expect(tapped, isTrue);
  });

  test('tapping a phone notification opens the order it is about', () async {
    final opened = <AppNote>[];
    final sub = notes.opens.listen(opened.add);
    notes.openFromPush({'type': 'order', 'action': 'track', 'orderId': 'o9'});
    notes.openFromPush({'type': 'new_order', 'orderId': 'o8'});
    await Future<void>.delayed(Duration.zero);
    expect([for (final n in opened) (n.orderId, n.action)], [('o9', 'track'), ('o8', 'jobs')]);
    await sub.cancel();
  });

  testWidgets('tracking shows the arrival time while the rider is live', (tester) async {
    final track = Track.fromJson({
      'status': 'InDelivery', 'leg': 'delivery', 'onTheWay': true,
      'rider': {'lat': 27.33, 'lng': 88.61, 'at': DateTime.now().toUtc().toIso8601String()},
      'home': {'lat': 27.34, 'lng': 88.60}, 'etaMinutes': 8, 'refreshSeconds': 5,
    });
    expect((track.live, track.refresh), (true, const Duration(seconds: 5)));
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: Scaffold(body: TrackHero(order: order('InDelivery'), track: track))));
    expect(find.text('Arriving in 8 min'), findsOneWidget);
    expect(find.text('LIVE · ELS-ABC123'), findsOneWidget);
    // Out for delivery is still the Ready stage on the stepper.
    expect(find.text('Ready'), findsOneWidget);
  });

  testWidgets('without a live rider, tracking says what is happening', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: Scaffold(body: TrackHero(order: order('Washing')))));
    expect(find.text('Being cleaned'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: Scaffold(body: TrackHero(order: order('Cancelled')))));
    expect(find.text('Order cancelled'), findsOneWidget);
    expect(find.text('Placed'), findsNothing, reason: 'no stages for a cancelled order');
  });

  testWidgets('the delivery PIN shows as four boxes', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const Scaffold(body: PinBoxes('4821'))));
    for (final d in ['4', '8', '2', '1']) {
      expect(find.text(d), findsOneWidget);
    }
  });

  testWidgets('the offer preview strikes out the old price', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const Scaffold(body: PushPreview(title: 'Sparkle season ✨', item: 'Dry clean · Saree', price: 249, oldPrice: 399))));
    final text = tester.widget<RichText>(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().startsWith('Get Dry'))).text as TextSpan;
    expect(text.toPlainText(), 'Get Dry clean · Saree @ ₹249 ₹399');
    TextSpan? old;
    text.visitChildren((span) {
      if (span is TextSpan && span.text == '₹399') old = span;
      return true;
    });
    expect(old?.style?.decoration, TextDecoration.lineThrough);
  });

  testWidgets('the cart pill shows the clothes and counts live as the cart changes', (tester) async {
    const shirt = CatalogItem(id: 's', name: 'Shirt', category: 'Men', price: 45, service: 'Wash & clean');
    const saree = CatalogItem(id: 'r', name: 'Saree', category: 'Women', price: 120, service: 'Dry clean');
    cart.add(shirt, 1);
    addTearDown(cart.reset);
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: Scaffold(body: CartBar(onTap: () {}))));
    expect(find.text('1 item · ${rupees(45)}'), findsOneWidget);
    expect(find.byType(ItemPhoto), findsOneWidget);
    cart.add(saree, 1);
    await tester.pumpAndSettle();
    expect(find.text('2 items · ${rupees(165)}'), findsOneWidget);
    expect(find.byType(ItemPhoto), findsNWidgets(2));
    expect(find.bySemanticsLabel('View cart, 2 items, ${rupees(165)}'), findsOneWidget);
  });
}
