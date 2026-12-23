import 'package:elaundry_sewa/models.dart';
import 'package:elaundry_sewa/screens/admin_wallet.dart';
import 'package:elaundry_sewa/screens/vendor_wallet.dart';
import 'package:elaundry_sewa/ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Json wallet({num balance = 10, num fee = 3, bool on = true, int minTopUp = 50, int maxTopUp = 5000}) => {
  'on': on,
  'balance': balance,
  'fee': fee,
  'ordersLeft': on ? (balance / fee).floor() : null,
  'canTakeOrders': !on || balance >= fee,
  'topUpReady': true,
  'minTopUp': minTopUp,
  'maxTopUp': maxTopUp,
  'coins': 350,
  'coinsPerRupee': 100,
  'maxCoinRupeesPerDay': 10,
  'coinRupeesLeftToday': 10,
  'coinRupeesNow': 3,
  'rewardsOn': true,
  'entries': [
    {'amount': -3, 'kind': 'OrderFee', 'order': 'ELS-ABC123', 'at': '2026-12-20T10:00:00'},
    {'amount': 3, 'kind': 'FeeReturned', 'order': 'ELS-ABC123', 'at': '2026-12-20T11:00:00'},
    {'amount': 2, 'kind': 'FromCoins', 'note': '200 coins', 'at': '2026-12-20T12:00:00'},
    {'amount': 100, 'kind': 'TopUp', 'note': 'Razorpay', 'at': '2026-12-20T12:00:00'},
    {'amount': 50, 'kind': 'Adjustment', 'note': 'Cash at the office', 'at': '2026-12-20T12:00:00'},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('wallet lines say what each change was', () {
    final w = FeeWallet.fromJson(wallet());
    expect(w.entries.map((e) => e.label), [
      'Platform fee for ELS-ABC123',
      'Fee back for ELS-ABC123',
      'From coins (200 coins)',
      'Added online',
      'Cash at the office',
    ]);
    expect(signedRupees(-3), '-₹3');
    expect(signedRupees(2.5), '+₹2.5');
  });

  test('quick top-up amounts stay within the limits', () {
    expect(FeeWallet.fromJson(wallet()).suggestions, [50, 100, 200, 500, 1000]);
    expect(FeeWallet.fromJson(wallet(minTopUp: 150, maxTopUp: 300)).suggestions, [150, 200, 300]);
  });

  testWidgets('the wallet card shows orders left, or what to add', (tester) async {
    Future<void> show(Json j) => tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: WalletCard(wallet: FeeWallet.fromJson(j))),
      ),
    );
    await show(wallet());
    expect(find.text('₹3 per order. Enough for 3 orders.'), findsOneWidget);
    await show(wallet(balance: 1));
    expect(find.text('Add at least ₹2 to get new orders. Each order costs ₹3.'), findsOneWidget);
    await show(wallet(on: false));
    expect(find.text('Platform fee is not charged yet'), findsOneWidget);
  });

  testWidgets('a top-up must be within the limits', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: TopUpSheet(wallet: FeeWallet.fromJson(wallet()))),
      ),
    );
    await tester.enterText(find.byType(TextFormField), '20');
    await tester.tap(find.text('Pay on Razorpay'));
    await tester.pump();
    expect(find.text('Enter whole rupees, from 50 to 5000'), findsOneWidget);
    await tester.tap(find.text('₹500'));
    await tester.pump();
    expect(find.widgetWithText(TextFormField, '500'), findsOneWidget);
  });

  testWidgets('wallet rules check the coin rate, cap and top-up limits', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: const Scaffold(
          body: WalletRulesForm({
            'on': false,
            'coinsPerRupee': 100,
            'maxCoinRupeesPerDay': 10,
            'minTopUp': 50,
            'maxTopUp': 5000,
            'fee': 3,
            'held': 0,
            'feesThisMonth': 0,
          }),
        ),
      ),
    );
    expect(find.textContaining('₹3 per order'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), '0');
    await tester.enterText(find.byType(TextFormField).at(1), '2000');
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter a whole number from 1 to 100000'), findsOneWidget);
    expect(find.text('Enter a whole number from 0 to 1000'), findsOneWidget);
  });

  test('coins moved to the wallet show in the coin history', () {
    final entry = CoinEntry.fromJson({'coins': -200, 'kind': 'Converted', 'order': null, 'at': '2026-12-20T12:00:00'});
    expect(entry.label, 'Moved to your fee wallet');
  });

  test('online earnings, coins paid back and withdrawals read plainly', () {
    final w = FeeWallet.fromJson({
      ...wallet(),
      'withdrawable': 0,
      'payout': {'upi': 'shop@okaxis', 'name': null, 'account': null, 'ifsc': null},
      'withdrawals': [
        {'amount': 500, 'status': 'Requested', 'to': 'UPI shop@okaxis', 'reference': null, 'requestedAt': '2026-12-21T10:00:00'},
      ],
      'entries': [
        {'amount': 1230, 'kind': 'OnlineEarning', 'order': 'ELS-34CE6B', 'at': '2026-12-21T09:00:00'},
        {'amount': 3, 'kind': 'CoinsRepaid', 'order': 'ELS-34CE6B', 'at': '2026-12-21T09:00:00'},
        {'amount': -500, 'kind': 'Withdrawal', 'note': 'UPI shop@okaxis', 'at': '2026-12-21T10:00:00'},
        {'amount': 500, 'kind': 'WithdrawalReturned', 'at': '2026-12-21T11:00:00'},
      ],
    });
    expect(w.entries.map((e) => e.label), [
      'Earned on ELS-34CE6B (paid online)',
      'Coins the customer used on ELS-34CE6B',
      'Withdrawn to UPI shop@okaxis',
      'Withdrawal not paid, back in wallet',
    ]);
    expect(w.payout!.label, 'UPI shop@okaxis');
    expect(w.waiting!.amount, 500);
  });
}
