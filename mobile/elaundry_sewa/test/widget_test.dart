import 'package:elaundry_sewa/app_config.dart';
import 'package:elaundry_sewa/job_alerts.dart';
import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/photos.dart';
import 'package:elaundry_sewa/screens/cart.dart';
import 'package:elaundry_sewa/screens/price_scan.dart';
import 'package:elaundry_sewa/screens/problems.dart';
import 'package:elaundry_sewa/screens/refer.dart';
import 'package:elaundry_sewa/screens/admin.dart';
import 'package:elaundry_sewa/screens/checkout.dart';
import 'package:elaundry_sewa/screens/report.dart';
import 'package:elaundry_sewa/screens/scan.dart';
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
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(find.text('Enter your email or phone number'), findsOneWidget);
    await tester.ensureVisible(find.text('New here? Create an account'));
    await tester.tap(find.text('New here? Create an account'));
    await tester.pump();
    await tester.ensureVisible(find.text('Servicer'));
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
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: const Scaffold(body: FeesForm({'platformFee': 3.0, 'deliveryFee': 100.0, 'marginPercent': 0.0})),
      ),
    );
    await tester.enterText(find.byType(TextFormField).at(0), '2.5');
    expect(find.text('Laundry fee per order'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(3), '60');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter whole rupees, from 0 to 1000'), findsOneWidget);
    expect(find.text('Enter a number from 0 to 50'), findsOneWidget);
  });

  testWidgets('the report chart shows the value of the tapped bar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: ReportChart(title: 'Sales', byDay: true, points: [(DateTime(2026, 1, 1), 100, 1), (DateTime(2026, 1, 2), 563, 2)]),
        ),
      ),
    );
    final bars = find.descendant(of: find.byType(ReportChart), matching: find.byType(GestureDetector)).first;
    await tester.tapAt(tester.getTopRight(bars) + const Offset(-20, 60));
    await tester.pump();
    expect(find.text('2 Jan: ₹563, 2 orders'), findsOneWidget);
  });

  Json order({required String status, bool atCounter = false, int tags = 0}) => {
    'id': 'x',
    'number': 'ELS-ABC123',
    'status': status,
    'amount': 363,
    'paymentMethod': 'Cash',
    'pieces': tags,
    'items': [],
    'preferences': [],
    'atCounter': atCounter,
    'tags': [
      for (var i = 1; i <= tags; i++) {'code': 'ABCDEFG$i', 'number': i, 'item': 'शर्ट Shirt', 'scanned': false},
    ],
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
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: ItemForm(shop: shop),
      ),
    );
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Required'), findsNWidgets(3));
    expect(find.text('Enter a price from 1 to 100000'), findsOneWidget);
  });

  test('cart lines keep the photo the clothes were scanned in', () {
    final cart = Cart()..add(shirt, 2, photo: '/scans/1.jpg');
    cart.add(shirt, 1);
    expect(cart.lines['s']!.photo, '/scans/1.jpg', reason: 'adding more by hand keeps the picture');
    cart.add(shirt, 1, photo: '/scans/2.jpg');
    expect(cart.lines['s']!.photo, '/scans/2.jpg');
    cart.setPhoto(shirt, null);
    expect(cart.lines['s']!.photo, isNull);
  });

  testWidgets('each cart line shows its photo, or a picture of the kind of item', (tester) async {
    final cart = Cart()
      ..add(shirt, 1, photo: '/not/on/this/phone.jpg')
      ..add(saree, 1);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: SingleChildScrollView(child: CartLines(cart))),
      ),
    );
    expect(find.byType(ItemPicture), findsOneWidget, reason: 'the shirt has its own photo');
    expect(find.byWidgetPredicate((w) => w is ItemPhoto && w.name == 'Saree'), findsOneWidget, reason: 'the saree has no photo, so it shows a saree picture');
    expect(find.bySemanticsLabel('Add a photo of Saree'), findsOneWidget);
    expect(ItemPicture.iconFor(const CatalogItem(id: 'b', name: 'Bedsheet', category: 'Household', price: 80, service: 'Wash & clean')), Icons.bed_outlined);
  });

  Json times({bool open = true}) => {
    'pickup': [
      {'from': '2026-01-02T08:00:00', 'to': '2026-01-02T11:00:00'},
    ],
    'delivery': [
      {'from': '2026-01-04T14:00:00', 'to': '2026-01-04T17:00:00'},
    ],
    'now': open ? {'from': '2026-01-02T09:40:00', 'to': '2026-01-02T10:40:00'} : null,
    'nowHours': {'from': 7, 'until': 19, 'minutes': 60},
  };

  testWidgets('book now is offered only in its hours', (tester) async {
    bool? chosen;
    Future<void> show(Json t, {bool now = false}) => tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: PickupModePicker(times: Times.fromJson(t), now: now, onChanged: (v) => chosen = v),
        ),
      ),
    );
    await show(times(open: false));
    expect(find.text('Book now is open from 7 AM to 7 PM. Choose a pickup time for now.'), findsOneWidget);
    await tester.tap(find.text('Book now'));
    expect(chosen, isNull, reason: 'closed');
    await show(times());
    await tester.tap(find.text('Book now'));
    expect(chosen, isTrue);
    await show(times(), now: true);
    expect(find.text('We pick up within about 60 minutes, by 10:40 AM.'), findsOneWidget);
    expect(Slot.deliverable(Times.fromJson(times()).deliveries, Times.fromJson(times()).now!, const Duration(hours: 48)).length, 1);
  });

  test('a book now order shows when it will be picked up', () {
    final o = Order.fromJson({...order(status: 'Confirmed'), 'pickupNow': true, 'pickupFrom': '2026-01-02T09:40:00', 'pickupTo': '2026-01-02T10:40:00'});
    expect(o.pickupText, 'Now, by 10:40 AM');
    expect(
      Order.fromJson({...order(status: 'Confirmed'), 'pickupFrom': '2026-01-02T08:00:00', 'pickupTo': '2026-01-02T11:00:00'}).pickupText,
      'Fri 2 Jan, 8 AM – 11 AM',
    );
  });

  test('new order alerts announce only orders that arrive after the first look', () async {
    Json job(String id, {bool now = false}) => {'id': id, 'number': 'ELS-$id', 'area': 'Gangtok 737101', 'pickupNow': now};
    final answers = [
      {
        'count': 1,
        'latest': [job('A')],
      },
      {
        'count': 1,
        'latest': [job('A')],
      },
      {
        'count': 3,
        'latest': [job('C', now: true), job('B'), job('A')],
      },
    ];
    final alerts = JobAlerts(fetch: () async => answers.removeAt(0));
    final heard = <List<String>>[];
    final sub = alerts.arrived.listen((jobs) => heard.add([for (final j in jobs) j.summary]));
    for (var i = 0; i < 3; i++) {
      await alerts.check();
    }
    await Future<void>.delayed(Duration.zero);
    expect(heard, [
      ['ELS-C · pickup now', 'ELS-B · Gangtok 737101'],
    ]);
    expect((alerts.count, alerts.fresh.length), (3, 2));
    alerts.markSeen();
    expect(alerts.fresh, isEmpty);
    await sub.cancel();
  });

  testWidgets('prices read from a photo are checked before they are saved', (tester) async {
    final shop = MyShop.fromJson({
      'id': 'x',
      'name': 'Shop',
      'open': true,
      'items': [
        {'id': 's', 'name': 'Shirt', 'category': 'Men', 'price': 45, 'service': 'Wash & clean'},
      ],
    });
    Json? sent;
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: PriceScanScreen(
          shop: shop,
          service: 'Wash & clean',
          rows: [
            PriceRow.fromJson({'name': 'Shirt', 'category': 'Men', 'price': 50, 'confidence': 'high', 'matchId': 's', 'currentPrice': 45}),
            PriceRow.fromJson({'name': 'Saree', 'category': 'Women', 'price': 150, 'confidence': 'low'}),
            PriceRow.fromJson({'name': 'Blanket', 'category': 'Household', 'price': null, 'confidence': 'low'}),
          ],
          send: (body) async => sent = body,
        ),
      ),
    );
    expect(find.text('Changes your price from ₹45 to ₹50'), findsOneWidget);
    expect(find.text('Hard to read. Please check this one.'), findsNWidgets(2));
    expect(find.text('Save 2 prices'), findsOneWidget, reason: 'a line without a price starts unticked');
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pump();
    await tester.tap(find.text('Save 3 prices'));
    await tester.pump();
    expect(find.text('1 to 100000'), findsOneWidget);
    expect(sent, isNull);
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pump();
    await tester.tap(find.text('Save 1 price'));
    await tester.pumpAndSettle();
    expect(sent, {
      'service': 'Wash & clean',
      'items': [
        {'name': 'Shirt', 'category': 'Men', 'price': 50.0},
      ],
    });
  });

  testWidgets('clothes are picked from the price list straight into the cart', (tester) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final cart = Cart()
      ..catalog = Catalog.fromJson({
        'shop': {'id': 'a', 'name': 'Fresh Fold Express'},
        'items': [
          {'id': 's', 'name': 'Shirt', 'category': 'Men', 'price': 45, 'service': 'Wash & clean'},
          {'id': 'w', 'name': 'Saree', 'category': 'Women', 'price': 300, 'service': 'Wash & clean'},
        ],
        'preferences': <String>[],
        'platformFee': 5,
        'deliveryFee': 20,
        'turnaroundHours': 48,
      });
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: ScanScreen(cart: cart, service: 'Wash & clean'),
      ),
    );
    // Photo scanning is off until an admin turns it on: the price list is the screen.
    expect(find.text('Scan a photo'), findsNothing);
    expect(find.text('Pick your clothes'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Photo && w.path == Photos.garment('traditional-saree')), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is AddButton && w.label == 'Saree'));
    await tester.pumpAndSettle();
    expect(cart.pieces, 1, reason: 'straight into the cart, no photo asked for yet');
    expect(cart.needPhotos.single.item.name, 'Saree', reason: 'the cart asks for it');
    expect(find.text('View cart'), findsOneWidget);
    expect(find.text('1 item · ₹300'), findsOneWidget);

    // Search and categories narrow the list.
    await tester.enterText(find.byType(TextField), 'shi');
    await tester.pumpAndSettle();
    expect(find.text('Saree'), findsNothing);
    expect(find.text('Shirt'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Women'));
    await tester.pumpAndSettle();
    expect(find.text('Shirt'), findsNothing);
  });

  testWidgets('with photo scanning on, a scan card sits above the price list', (tester) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    appConfig.apply({'photoScan': true});
    addTearDown(() => appConfig.apply({}));
    final cart = Cart()
      ..catalog = Catalog.fromJson({
        'shop': {'id': 'a', 'name': 'Fresh Fold Express'},
        'items': [
          {'id': 's', 'name': 'Shirt', 'category': 'Men', 'price': 45, 'service': 'Wash & clean'},
        ],
        'preferences': <String>[],
        'platformFee': 5,
        'deliveryFee': 20,
        'turnaroundHours': 48,
      });
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: ScanScreen(cart: cart, service: 'Wash & clean'),
      ),
    );
    expect(find.text('Scan a photo'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Or pick from the price list'), findsOneWidget);
    expect(find.text('FOR A GOOD SCAN'), findsOneWidget);
  });

  testWidgets('old clothes can be added to a pickup as a donation, up to 30', (tester) async {
    var pieces = 0;
    Future<void> show() => tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DonateCard(pieces: pieces, coinsPerPiece: 10, onChanged: (n) => setState(() => pieces = n)),
          ),
        ),
      ),
    );
    await show();
    expect(find.text('Pieces to donate'), findsNothing, reason: 'off until they turn it on');
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(pieces, 1);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('One more'));
      await tester.pump();
    }
    expect(find.text('3'), findsOneWidget);
    expect(find.textContaining('You get 30 coins once the laundry collects them'), findsOneWidget);
    pieces = 30;
    await show();
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add_rounded)).onPressed, isNull, reason: 'no more than 30');
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(pieces, 0);
  });

  test('a donation reads as promised, then as collected with its coins', () {
    String note(Json extra) {
      final o = Order.fromJson({...order(status: 'Confirmed'), ...extra});
      final w = DonationNote(o).build(_FakeContext()) as Container;
      return ((w.child as Row).children.last as Expanded).child is Text ? (((w.child as Row).children.last as Expanded).child as Text).data! : '';
    }

    expect(note({'donatePieces': 4}), 'Donating 4 old pieces, collected with the pickup');
    expect(note({'donatePieces': 4, 'donatedPieces': 3, 'donationCoins': 30}), 'Donated 3 old pieces · +30 coins. Thank you!');
    expect(note({'donatePieces': 1, 'donatedPieces': 0}), 'No donated clothes were collected');
    expect(Order.fromJson(order(status: 'Confirmed')).donatePieces, 0, reason: 'older servers send nothing');
  });

  test('referral coins read as inviting or joining, and the share text carries the code', () {
    CoinEntry entry(String kind) => CoinEntry.fromJson({'coins': 50, 'kind': kind, 'order': 'ELS-1', 'at': '2026-12-22T10:00:00'});
    expect(entry('Referral').label, 'A friend you invited got their first order');
    expect(entry('Joined').label, "Welcome bonus for joining with a friend's code");
    Json r(bool on) => {
      'code': 'K7MQ2X',
      'on': on,
      'referrerCoins': 100,
      'friendCoins': 50,
      'joined': 0,
      'ordered': 0,
      'earned': 0,
      'invitedBy': null,
      'canUseCode': true,
    };
    expect(Referral.fromJson(r(true)).message, contains('code K7MQ2X and get 50 coins'));
    expect(Referral.fromJson(r(false)).message, allOf(contains('K7MQ2X'), isNot(contains('coins'))), reason: 'no coins promised while paused');
  });

  Json problem({String status = 'Open', String? resolution, List<Json> messages = const []}) => {
    'id': 'p1',
    'orderId': 'o1',
    'order': 'ELS-ABC123',
    'shop': 'Test Laundry',
    'type': 'Damaged',
    'typeName': 'Damaged',
    'status': status,
    'note': 'The left sleeve came back torn.',
    'items': ['Shirt'],
    'resolution': resolution,
    'createdAt': '2026-12-22T09:00:00',
    'updatedAt': '2026-12-22T09:30:00Z',
    'photos': <String>[],
    'messages': messages,
    'customer': null,
  };

  test('problem reports read server times as UTC and name their statuses', () {
    final r = ProblemReport.fromJson(
      problem(
        messages: [
          {'role': 'laundry', 'text': 'Sorry!', 'at': '2026-12-22T09:15:00'},
        ],
      ),
    );
    expect(r.createdAt, DateTime.utc(2026, 12, 22, 9).toLocal());
    expect(r.updatedAt, DateTime.utc(2026, 12, 22, 9, 30).toLocal());
    expect(r.messages.single.at, DateTime.utc(2026, 12, 22, 9, 15).toLocal());
    expect([r.closed, ProblemReport.fromJson(problem(status: 'Rejected')).closed], [false, true]);
    expect(problemStatusName('InReview'), 'In review');
    expect(r.photoPath('x'), 'problems/p1/photos/x');
  });

  testWidgets('reporting a problem needs a type and a note, and offers the order items', (tester) async {
    final o = Order.fromJson(order(status: 'Completed'));
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: ReportProblemScreen(order: o),
      ),
    );
    for (final (_, label, _) in problemTypes) {
      expect(find.text(label), findsOneWidget);
    }
    for (final name in {for (final i in o.items) i.name}) {
      expect(find.widgetWithText(FilterChip, name), findsOneWidget);
    }
    await tester.ensureVisible(find.text('Send report'));
    await tester.tap(find.text('Send report'));
    await tester.pump();
    expect(find.text('Choose what went wrong'), findsOneWidget);
    expect(find.text('Tell us a little more'), findsOneWidget);
    expect(find.textContaining('it is agreed with you and written on the report'), findsOneWidget);
  });

  testWidgets('only the laundry and admins get status buttons, and closing asks what was decided', (tester) async {
    // A phone-height screen, so the whole report is built.
    tester.view
      ..physicalSize = const Size(1080, 3200)
      ..devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    final r = ProblemReport.fromJson(problem());
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: ProblemScreen(report: r),
      ),
    );
    expect(find.text('Resolve'), findsNothing);
    expect(find.text('Write a reply'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: ProblemScreen(report: r, staffBase: 'shop/problems'),
      ),
    );
    expect(find.text('Mark in review'), findsOneWidget);
    await tester.ensureVisible(find.text('Resolve'));
    await tester.tap(find.text('Resolve'));
    await tester.pumpAndSettle();
    expect(find.text('Resolve this report'), findsOneWidget);
    expect(find.textContaining('The app does not move money'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Resolve').last);
    await tester.pump();
    expect(find.text('Write what was decided'), findsWidgets);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Resolve this report'), findsNothing, reason: 'Back closes the dialog without a change');
    final closed = ProblemReport.fromJson(problem(status: 'Resolved', resolution: 'Mended and ₹50 refunded at the shop.'));
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: ProblemScreen(key: const ValueKey('closed'), report: closed, staffBase: 'admin/problems'),
      ),
    );
    expect(find.text('Reopen'), findsOneWidget);
    expect(find.text('Mended and ₹50 refunded at the shop.'), findsOneWidget);
  });

  testWidgets("sign-up offers a friend's code for customers only, and it can be removed", (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const SignInScreen(register: true)));
    expect(find.text("Have a friend's code?"), findsOneWidget);
    await tester.ensureVisible(find.text("Have a friend's code?"));
    await tester.tap(find.text("Have a friend's code?"));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, "Friend's code"), findsOneWidget);
    await tester.ensureVisible(find.byTooltip("Remove friend's code"));
    await tester.tap(find.byTooltip("Remove friend's code"));
    await tester.pump();
    expect(find.widgetWithText(TextFormField, "Friend's code"), findsNothing);
    await tester.ensureVisible(find.text('Servicer'));
    await tester.tap(find.text('Servicer'));
    await tester.pump();
    expect(find.text("Have a friend's code?"), findsNothing);
  });
}

class _FakeContext extends Fake implements BuildContext {}
