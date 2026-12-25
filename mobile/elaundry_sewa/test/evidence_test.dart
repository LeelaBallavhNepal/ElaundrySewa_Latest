import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/photos.dart';
import 'package:elaundry_sewa/razorpay.dart';
import 'package:elaundry_sewa/screens/cart.dart';
import 'package:elaundry_sewa/screens/my_orders.dart';
import 'package:elaundry_sewa/state.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const shirt = CatalogItem(id: 's', name: 'Shirt', category: 'Men', price: 45, service: 'Wash & clean');
const saree = CatalogItem(id: 'r', name: 'Saree', category: 'Women', price: 120, service: 'Wash & clean');

Catalog catalog() => Catalog.fromJson({
  'shop': {'id': 'a', 'name': 'Fresh Fold Express'},
  'items': [
    {'id': 's', 'name': 'Shirt', 'category': 'Men', 'price': 45, 'service': 'Wash & clean'},
    {'id': 'r', 'name': 'Saree', 'category': 'Women', 'price': 120, 'service': 'Wash & clean'},
  ],
  'preferences': <String>[],
  'platformFee': 5,
  'deliveryFee': 20,
  'turnaroundHours': 48,
});

Json order(String status, {bool canPay = false, List<Json> items = const []}) => {
  'id': 'o1',
  'number': 'ELS-823035',
  'status': status,
  'amount': 343,
  'paymentMethod': 'Paid online',
  'pieces': 3,
  'items': items,
  'preferences': [],
  'canPay': canPay,
};

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test("Razorpay's checkout gets the person's phone and email filled in and locked, and leaves out what isn't known", () {
    final options = checkoutOptions({
      'key': 'rzp_test_x',
      'order': 'order_1',
      'amount': 34300,
      'currency': 'INR',
      'name': 'eLaundry Sewa',
      'description': 'Order ELS-823035',
      'prefill': {'name': 'Mina Sharma', 'email': null, 'contact': '+917012345678'},
    });
    expect(options['order_id'], 'order_1');
    expect(options['amount'], 34300);
    expect(options['prefill'], {'name': 'Mina Sharma', 'contact': '+917012345678'});
    expect(options['readonly'], {'contact': true, 'email': false});
    expect(options['hidden'], {'contact': true, 'email': false});
  });

  test("Razorpay's failure reason is read from the JSON Android sends", () {
    expect(failureText('{"error":{"code":"BAD_REQUEST_ERROR","description":"Payment failed"}}'), 'Payment failed');
    expect(failureText('{"error":{"description":"undefined"}}'), isNull);
    expect(failureText('Network error'), 'Network error');
    expect(failureText(null), isNull);
  });

  test('each line sends the id of its photo, and a scan shared by two lines sends the same id', () {
    final cart = Cart()
      ..catalog = catalog()
      ..add(shirt, 2, photo: '/scan.jpg')
      ..add(saree, 1, photo: '/scan.jpg');
    expect(cart.linesJson({'/scan.jpg': 'p1'}), [
      {'priceId': 's', 'count': 2, 'photoId': 'p1'},
      {'priceId': 'r', 'count': 1, 'photoId': 'p1'},
    ]);
    expect(cart.linesJson().first.containsKey('photoId'), isFalse);
  });

  test('every piece sent for pickup needs a photo; at the counter none does', () {
    final pickup = Cart()
      ..catalog = catalog()
      ..add(shirt, 1)
      ..add(saree, 1, photo: '/saree.jpg');
    expect(pickup.needPhotos.map((l) => l.item.name), ['Shirt']);
    final counter = Cart(counter: true)
      ..catalog = catalog()
      ..add(shirt, 1);
    expect(counter.needPhotos, isEmpty);
  });

  testWidgets('the cart asks for the missing photos before checkout', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    cart
      ..catalog = catalog()
      ..add(shirt, 2);
    addTearDown(cart.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: CartView(onPlaced: (_) {}),
      ),
    );
    expect(find.byType(PhotosNeededNote), findsOneWidget);
    expect(find.text('Photo needed: tap to add'), findsOneWidget);
    expect(find.text('Add a photo to continue'), findsOneWidget);
    await tester.tap(find.text('Add a photo to continue'));
    await tester.pumpAndSettle();
    expect(find.text('Photo of Shirt (2)'), findsOneWidget, reason: 'the button opens the photo for the piece still missing one');
    expect(find.text('Take a photo'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    cart.setPhoto(shirt, '/shirt.jpg');
    await tester.pumpAndSettle();
    expect(find.byType(PhotosNeededNote), findsNothing);
    expect(find.textContaining('Proceed to checkout'), findsOneWidget);
  });

  testWidgets('with several items missing a photo, one photo of them all is asked for', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    cart
      ..catalog = catalog()
      ..add(shirt, 2)
      ..add(saree, 1);
    addTearDown(cart.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: CartView(onPlaced: (_) {}),
      ),
    );
    await tester.tap(find.text('Add a photo to continue'));
    await tester.pumpAndSettle();
    expect(find.text('Photo of your clothes'), findsOneWidget);
    expect(find.textContaining('Lay out all 3 pieces together'), findsOneWidget);
    expect(find.text('Choose from gallery'), findsOneWidget);
  });

  testWidgets('an order in the list shows where it is, not its clothes', (tester) async {
    Future<String> pictureFor(String status) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: OrderThumb(Order.fromJson(order(status))))));
      return tester.widget<Photo>(find.byType(Photo)).path;
    }

    expect(await pictureFor('InDelivery'), Photos.van);
    expect(await pictureFor('Washing'), Photos.washer);
    expect(await pictureFor('Completed'), Photos.towels);
    expect(await pictureFor('ConfirmOrder'), Photos.wallet);
    expect(find.byIcon(JobStage.newJob.icon), findsOneWidget, reason: "the stage's icon sits on the corner");
  });

  testWidgets("the order's items show the customer's photos, loaded with the sign-in", (tester) async {
    final o = Order.fromJson(
      order(
        'Washing',
        items: [
          {'name': 'Shirt', 'count': 2, 'price': 45, 'photo': 'p1'},
          {'name': 'Saree', 'count': 1, 'price': 120},
        ],
      ),
    );
    expect(o.items.first.photoPath(o.id), 'orders/o1/photos/p1');
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: SingleChildScrollView(child: OrderContents(o))),
      ),
    );
    expect(find.byType(SignedInPhoto), findsOneWidget);
    expect(find.bySemanticsLabel('Photo of Shirt'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is ItemPhoto && w.name == 'Saree'), findsOneWidget, reason: 'no photo: the garment picture');
  });
}
