import 'dart:math';

import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'rewards.dart';

/// A laundry's prepaid wallet for the platform fee, and its coins.
class FeeWallet {
  FeeWallet.fromJson(Json j)
      : on = j['on'],
        balance = j['balance'],
        fee = j['fee'],
        ordersLeft = j['ordersLeft'],
        canTakeOrders = j['canTakeOrders'],
        topUpReady = j['topUpReady'],
        minTopUp = j['minTopUp'],
        maxTopUp = j['maxTopUp'],
        coins = j['coins'],
        coinsPerRupee = j['coinsPerRupee'],
        maxCoinRupeesPerDay = j['maxCoinRupeesPerDay'],
        coinRupeesLeftToday = j['coinRupeesLeftToday'],
        coinRupeesNow = j['coinRupeesNow'],
        rewardsOn = j['rewardsOn'],
        minWithdrawal = j['minWithdrawal'] ?? 100,
        withdrawable = j['withdrawable'] ?? 0,
        payout = j['payout'] == null ? null : Payout.fromJson(j['payout']),
        withdrawals = [for (final w in j['withdrawals'] ?? const []) WithdrawalLine.fromJson(w)],
        earnedOnlineMonth = j['month']?['earnedOnline'] ?? 0,
        feesMonth = j['month']?['fees'] ?? 0,
        withdrawnMonth = j['month']?['withdrawn'] ?? 0,
        entries = [for (final e in j['entries']) WalletLine.fromJson(e)];
  final bool on, canTakeOrders, topUpReady, rewardsOn;
  final num balance, fee;

  /// Withdrawals: the smallest one, what can be taken out now (0 while one is waiting), and where it is paid.
  final int minWithdrawal;
  final num withdrawable;
  final Payout? payout;
  final List<WithdrawalLine> withdrawals;

  /// This month: the share of online orders added, platform fees taken, and money withdrawn.
  final num earnedOnlineMonth, feesMonth, withdrawnMonth;

  WithdrawalLine? get waiting => withdrawals.where((w) => w.status == 'Requested').firstOrNull;
  final int? ordersLeft;
  final int minTopUp, maxTopUp, coins, coinsPerRupee, maxCoinRupeesPerDay, coinRupeesLeftToday, coinRupeesNow;
  final List<WalletLine> entries;

  /// Quick amounts to add, within the admin's limits.
  List<int> get suggestions => {for (final a in [minTopUp, 100, 200, 500, 1000]) a.clamp(minTopUp, maxTopUp)}.toList()..sort();
}

class WalletLine {
  WalletLine.fromJson(Json j)
      : amount = j['amount'],
        kind = j['kind'],
        order = j['order'],
        note = j['note'],
        laundry = j['laundry'],
        at = DateTime.parse(j['at']);
  final num amount;
  final String kind;
  final String? order, note, laundry;
  final DateTime at;

  String get label => switch (kind) {
        'TopUp' => 'Added online',
        'FromCoins' => 'From coins${note == null ? '' : ' ($note)'}',
        'OrderFee' => 'Platform fee for ${order ?? 'an order'}',
        'FeeReturned' => 'Fee back for ${order ?? 'a cancelled order'}',
        'OnlineEarning' => 'Earned on ${order ?? 'an online order'} (paid online)',
        'CoinsRepaid' => 'Coins the customer used on ${order ?? 'an order'}',
        'Withdrawal' => 'Withdrawn${note == null ? '' : ' to $note'}',
        'WithdrawalReturned' => 'Withdrawal not paid, back in wallet',
        _ => note ?? 'Changed by eLaundrySewa',
      };
}

/// Where withdrawals are paid. The account number comes back masked.
class Payout {
  Payout.fromJson(Json j)
      : upi = j['upi'],
        name = j['name'],
        account = j['account'],
        ifsc = j['ifsc'];
  final String? upi, name, account, ifsc;

  String get label => account != null ? 'A/c $account · $ifsc' : 'UPI $upi';
}

class WithdrawalLine {
  WithdrawalLine.fromJson(Json j)
      : amount = j['amount'],
        status = j['status'],
        to = j['to'],
        reference = j['reference'],
        at = DateTime.parse(j['requestedAt']);
  final num amount;
  final String status, to;
  final String? reference;
  final DateTime at;
}

String signedRupees(num v) => '${v > 0 ? '+' : ''}${rupees(v)}';

/// Opens the wallet, and says why when a laundry was refused an order for a low balance.
Future<void> openFeeWallet(BuildContext context, {String? reason}) async {
  if (reason != null) showMessage(context, reason);
  await Navigator.push(context, MaterialPageRoute(builder: (_) => const FeeWalletScreen()));
}

class FeeWalletScreen extends StatefulWidget {
  const FeeWalletScreen({super.key});

  @override
  State<FeeWalletScreen> createState() => _FeeWalletScreenState();
}

class _FeeWalletScreenState extends State<FeeWalletScreen> with WidgetsBindingObserver {
  FeeWallet? _wallet;
  Wallet? _coins;
  String? _error;

  /// The top-up opened in the browser, checked again when the app comes back.
  String? _waiting;
  int _convert = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waiting != null) _check(quiet: true);
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([api.get('shop/wallet'), api.wallet()]);
      if (!mounted) return;
      setState(() {
        _wallet = FeeWallet.fromJson(results[0]);
        _coins = results[1] as Wallet;
        _convert = _convert.clamp(1, max(1, _wallet!.coinRupeesNow));
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      _wallet == null ? setState(() => _error = e.message) : showMessage(context, e.message);
    }
  }

  Future<void> _topUp() async {
    final w = _wallet!;
    final amount = await showModalBottomSheet<int>(context: context, isScrollControlled: true, builder: (_) => TopUpSheet(wallet: w));
    if (amount == null || !mounted) return;
    final link = await api.post('shop/wallet/topup', {'amount': amount});
    _waiting = link['id'];
    final opened = await launchUrl(Uri.parse(link['url']), mode: LaunchMode.externalApplication);
    if (!opened && mounted) showMessage(context, "Couldn't open the payment page.");
    if (mounted) setState(() {});
  }

  Future<void> _check({bool quiet = false}) async {
    final id = _waiting;
    if (id == null) return;
    try {
      final result = await api.post('shop/wallet/topup/$id/check');
      if (!mounted) return;
      if (result['status'] != 'Waiting') _waiting = null;
      if (!quiet || result['status'] == 'Paid') {
        showMessage(context, switch (result['status']) {
          'Paid' => 'Payment received. Your wallet is topped up.',
          'Expired' => 'That payment link has expired. Start a new top-up.',
          _ => result['checkedNow'] == true ? "We haven't received the payment yet." : "Couldn't check the payment. Try again in a moment.",
        });
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted && !quiet) showMessage(context, e.message);
    }
  }

  Future<void> _convertCoins() async {
    await api.post('shop/wallet/convert', {'rupees': _convert});
    if (!mounted) return;
    showMessage(context, '${rupees(_convert)} added to your wallet.');
    await _load();
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Future<void> _editPayout() async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => PayoutScreen(current: _wallet!.payout)));
    if (saved == true) _load();
  }

  Future<void> _withdraw() async {
    final w = _wallet!;
    if (w.payout == null) {
      showMessage(context, 'First add where we should pay you: your UPI id or bank account.');
      return _editPayout();
    }
    final amount = await showModalBottomSheet<int>(context: context, isScrollControlled: true, builder: (_) => WithdrawSheet(wallet: w));
    if (amount == null || !mounted) return;
    final json = await api.post('shop/wallet/withdraw', {'amount': amount});
    if (!mounted) return;
    setState(() => _wallet = FeeWallet.fromJson(json));
    showMessage(context, 'Asked for ${rupees(amount)}. We pay it to ${w.payout!.label}, usually within 2 working days.');
  }

  @override
  Widget build(BuildContext context) {
    final w = _wallet, c = _coins;
    return Scaffold(
      backgroundColor: pageGrey,
      appBar: AppBar(title: const Text('Wallet'), backgroundColor: pageGrey),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : w == null || c == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                    WalletCard(wallet: w),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: w.waiting != null ? null : _withdraw,
                          icon: const Icon(Icons.account_balance_rounded),
                          label: const Text('Withdraw'),
                        ),
                      ),
                      if (w.on && w.topUpReady) ...[
                        const SizedBox(width: 10),
                        Expanded(child: OutlinedButton.icon(onPressed: _topUp, icon: const Icon(Icons.add_rounded), label: const Text('Add money'))),
                      ],
                    ]),
                    if (_waiting != null) ...[
                      const SizedBox(height: 8),
                      BusyButton(label: "I've paid, check now", tonal: true, onPressed: () => _check()),
                    ],
                    if (w.waiting case final waiting?) ...[
                      const SizedBox(height: 12),
                      _Note(
                        icon: Icons.schedule_rounded,
                        text: 'You asked for ${rupees(waiting.amount)} on ${DateFormat('d MMM').format(waiting.at)}. We pay it to ${waiting.to}, usually within 2 working days.',
                      ),
                    ],
                    const SectionTitle('How your money works'),
                    const _Note(
                      icon: Icons.payments_outlined,
                      text: 'Cash orders: you keep the cash. The platform fee comes out of this wallet when you accept the order, '
                          'and coins the customer used come back into it after delivery.',
                    ),
                    const SizedBox(height: 8),
                    const _Note(
                      icon: Icons.credit_card_rounded,
                      text: 'Online orders: the customer pays us. After delivery your earnings, fee already taken, come into this wallet. Withdraw them to your bank or UPI.',
                    ),
                    const SectionTitle('Where we pay you'),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: const CircleAvatar(backgroundColor: Color(0xFFEEF4F3), child: Icon(Icons.account_balance_outlined, color: midnight)),
                        title: Text(w.payout?.label ?? 'Add UPI or bank account', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(w.payout?.name ?? 'Needed before your first withdrawal'),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: _editPayout,
                      ),
                    ),
                    if (w.withdrawals.isNotEmpty) ...[
                      const SectionTitle('Withdrawals'),
                      for (final x in w.withdrawals)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${rupees(x.amount)} to ${x.to}'),
                          subtitle: Text([
                            DateFormat('d MMM, h:mm a').format(x.at),
                            switch (x.status) { 'Paid' => 'Paid, ref ${x.reference}', 'Rejected' => 'Not paid: ${x.reference}', _ => 'Waiting to be paid' },
                          ].join(' · ')),
                          trailing: Icon(
                            switch (x.status) { 'Paid' => Icons.check_circle_rounded, 'Rejected' => Icons.undo_rounded, _ => Icons.schedule_rounded },
                            color: switch (x.status) { 'Paid' => const Color(0xFF1B7F4B), 'Rejected' => muted, _ => deepGold },
                          ),
                        ),
                    ],
                    if (w.on) ...[
                      const SectionTitle('Use your coins'),
                      Text(
                        'You have ${c.balance} coins. ${w.coinsPerRupee} coins = ₹1 in your wallet, up to ${rupees(w.maxCoinRupeesPerDay)} a day '
                        '(${rupees(w.coinRupeesLeftToday)} left today).',
                        style: const TextStyle(color: muted),
                      ),
                      const SizedBox(height: 10),
                      if (w.coinRupeesNow > 0) ...[
                        Row(children: [
                          Text(rupees(_convert), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ink)),
                          const Spacer(),
                          IconButton(
                            tooltip: '₹1 less',
                            icon: const Icon(Icons.remove_circle_outline_rounded),
                            onPressed: _convert <= 1 ? null : () => setState(() => _convert--),
                          ),
                          IconButton(
                            tooltip: '₹1 more',
                            icon: const Icon(Icons.add_circle_outline_rounded),
                            onPressed: _convert >= w.coinRupeesNow ? null : () => setState(() => _convert++),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        BusyButton(label: 'Move to wallet for ${_convert * w.coinsPerRupee} coins', tonal: true, onPressed: _convertCoins),
                      ],
                      if (c.on && w.rewardsOn) ...[
                        const SizedBox(height: 4),
                        _earn(Icons.casino_outlined, 'Spin the wheel', c.canSpin ? 'One free spin every day' : 'Come back tomorrow for the next spin',
                            c.canSpin ? () => _open(SpinScreen(c.wheel)) : null),
                        _earn(Icons.smart_display_outlined, 'Watch an ad', c.adsLeft > 0 ? '+${c.coinsPerAd} coins each, ${c.adsLeft} left today' : 'No more ads today',
                            c.adsLeft > 0 ? () => _open(const AdScreen()) : null),
                      ],
                    ],
                    const SectionTitle('History'),
                    if (w.entries.isEmpty) const Text('Nothing yet.', style: TextStyle(color: muted)),
                    for (final e in w.entries) WalletLineTile(e),
                  ]),
                ),
    );
  }

  Widget _earn(IconData icon, String title, String text, VoidCallback? onTap) => Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: CircleAvatar(backgroundColor: brandTeal.withValues(alpha: .12), child: Icon(icon, color: brandTeal)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(text),
          trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}

/// A short explanation with an icon, on a white card.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: hairline)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: deepGold, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(color: ink, fontSize: 13.5, height: 1.4))),
        ]),
      );
}

/// The balance on navy glass, what it is good for, and this month's money in and out.
class WalletCard extends StatelessWidget {
  const WalletCard({super.key, required this.wallet});
  final FeeWallet wallet;

  @override
  Widget build(BuildContext context) {
    final w = wallet;
    final low = w.on && !w.canTakeOrders;
    const soft = TextStyle(color: Color(0xCCFFFFFF), fontSize: 13);
    Widget figure(String label, num value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(rupees(value), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800))),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 11.5)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: low ? const [Color(0xFF8A3B12), Color(0xFF5B230A)] : const [Color(0xFF1A6B72), Color(0xFF0F4E55), midnight],
        ),
        border: Border.all(color: const Color(0x40FFFFFF)),
        boxShadow: const [BoxShadow(color: Color(0x330B3C42), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('WALLET', style: TextStyle(color: brandYellow, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.6)),
          const Spacer(),
          const Icon(Icons.account_balance_wallet_rounded, color: brandYellow, size: 26),
        ]),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(rupees(w.balance), style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1)),
        ),
        const SizedBox(height: 4),
        Text(
          !w.on
              ? 'Not in use yet'
              : w.canTakeOrders
                  ? '${rupees(w.fee)} per order. Enough for ${w.ordersLeft ?? 'all'} ${w.ordersLeft == 1 ? 'order' : 'orders'}.'
                  : 'Add at least ${rupees(w.fee - w.balance)} to get new orders. Each order costs ${rupees(w.fee)}.',
          style: soft,
        ),
        const SizedBox(height: 16),
        Container(height: 1, color: const Color(0x26FFFFFF)),
        const SizedBox(height: 12),
        Row(children: [
          figure('Earned online', w.earnedOnlineMonth),
          figure('Platform fees', w.feesMonth),
          figure('Withdrawn', w.withdrawnMonth),
        ]),
        const SizedBox(height: 2),
        const Text('This month', style: TextStyle(color: Color(0x80FFFFFF), fontSize: 11)),
      ]),
    );
  }
}

/// How much to withdraw. Returns whole rupees, or null.
class WithdrawSheet extends StatefulWidget {
  const WithdrawSheet({super.key, required this.wallet});
  final FeeWallet wallet;

  @override
  State<WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<WithdrawSheet> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: '${widget.wallet.withdrawable.floor()}');

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  String? _check(String? v) {
    final w = widget.wallet;
    final n = int.tryParse(v!.trim());
    if (w.withdrawable < w.minWithdrawal) return 'You need at least ${rupees(w.minWithdrawal)} in your wallet to withdraw';
    return n != null && n >= w.minWithdrawal && n <= w.withdrawable ? null : 'Enter whole rupees, from ${w.minWithdrawal} to ${w.withdrawable.floor()}';
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.wallet;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Withdraw', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink)),
          const SizedBox(height: 4),
          Text('To ${w.payout?.label}. You can take out up to ${rupees(w.withdrawable)}.', style: const TextStyle(color: muted)),
          if (w.on) ...[
            const SizedBox(height: 4),
            Text('Keep ${rupees(w.fee)} or more to pay the platform fee on your next cash order.', style: const TextStyle(color: muted, fontSize: 12.5)),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
            validator: _check,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) Navigator.pop(context, int.parse(_amount.text.trim()));
              },
              child: const Text('Ask for payment'),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Where withdrawals are paid: a UPI id, a bank account, or both. Pops true once saved.
class PayoutScreen extends StatefulWidget {
  const PayoutScreen({super.key, this.current});
  final Payout? current;

  @override
  State<PayoutScreen> createState() => _PayoutScreenState();
}

class _PayoutScreenState extends State<PayoutScreen> {
  final _form = GlobalKey<FormState>();
  late final _upi = TextEditingController(text: widget.current?.upi);
  late final _name = TextEditingController(text: widget.current?.name);
  final _account = TextEditingController();
  late final _ifsc = TextEditingController(text: widget.current?.ifsc);

  @override
  void dispose() {
    for (final c in [_upi, _name, _account, _ifsc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final account = _account.text.replaceAll(' ', '');
    await api.post('shop/wallet/payout', {
      'upi': _upi.text.trim(),
      'accountName': _name.text.trim(),
      // The saved account comes back masked, so it is sent only when typed; left empty, the saved one stays.
      if (account.isNotEmpty) 'accountNumber': account,
      'ifsc': _ifsc.text.trim(),
    });
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final bank = _account.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Where we pay you')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Add a UPI id, a bank account, or both. Only you and eLaundrySewa see them.', style: TextStyle(color: muted)),
          const SizedBox(height: 16),
          TextFormField(
            controller: _upi,
            decoration: const InputDecoration(labelText: 'UPI id', hintText: 'name@bank'),
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              final t = v!.trim();
              if (t.isEmpty) return _account.text.trim().isEmpty ? 'Enter a UPI id or a bank account' : null;
              return RegExp(r'^[\w.\-]{2,256}@[A-Za-z][A-Za-z0-9]{1,64}$').hasMatch(t) ? null : 'Enter a UPI id like name@bank';
            },
          ),
          const SectionTitle('Bank account'),
          if (widget.current?.account != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('Saved: ${widget.current!.account}. Type the full number again to keep or change it.', style: const TextStyle(color: muted, fontSize: 12.5)),
            ),
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Account holder name'),
            textCapitalization: TextCapitalization.words,
            validator: (v) => bank && v!.trim().isEmpty ? 'Enter the name on the account' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _account,
            decoration: const InputDecoration(labelText: 'Account number'),
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            validator: (v) {
              final t = v!.replaceAll(' ', '');
              return t.isEmpty || RegExp(r'^\d{9,18}$').hasMatch(t) ? null : 'Enter 9 to 18 digits';
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _ifsc,
            decoration: const InputDecoration(labelText: 'IFSC', hintText: 'SBIN0001234'),
            textCapitalization: TextCapitalization.characters,
            validator: (v) {
              if (!bank) return null;
              return RegExp(r'^[A-Za-z]{4}0[A-Za-z0-9]{6}$').hasMatch(v!.trim()) ? null : 'Enter the 11-letter IFSC, like SBIN0001234';
            },
          ),
          const SizedBox(height: 20),
          BusyButton(label: 'Save', onPressed: _save),
        ]),
      ),
    );
  }
}

class WalletLineTile extends StatelessWidget {
  const WalletLineTile(this.line, {super.key, this.showLaundry = false});
  final WalletLine line;
  final bool showLaundry;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(showLaundry && line.laundry != null ? '${line.laundry}: ${line.label}' : line.label),
        subtitle: Text(DateFormat('d MMM, h:mm a').format(line.at)),
        trailing: Text(signedRupees(line.amount),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: line.amount > 0 ? const Color(0xFF1B7F4B) : ink)),
      );
}

/// Picks how much to add. Returns the whole rupees, or null.
class TopUpSheet extends StatefulWidget {
  const TopUpSheet({super.key, required this.wallet});
  final FeeWallet wallet;

  @override
  State<TopUpSheet> createState() => _TopUpSheetState();
}

class _TopUpSheetState extends State<TopUpSheet> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: '${widget.wallet.suggestions.length > 1 ? widget.wallet.suggestions[1] : widget.wallet.minTopUp}');

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  String? _check(String? v) {
    final w = widget.wallet;
    final n = int.tryParse(v!.trim());
    return n != null && n >= w.minTopUp && n <= w.maxTopUp ? null : 'Enter whole rupees, from ${w.minTopUp} to ${w.maxTopUp}';
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.wallet;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Add money', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink)),
          const SizedBox(height: 4),
          Text('Each order costs ${rupees(w.fee)}. You pay on Razorpay and come back here.', style: const TextStyle(color: muted)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final a in w.suggestions) ActionChip(label: Text(rupees(a)), onPressed: () => setState(() => _amount.text = '$a')),
          ]),
          const SizedBox(height: 12),
          TextFormField(
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
            validator: _check,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) Navigator.pop(context, int.parse(_amount.text.trim()));
              },
              child: const Text('Pay on Razorpay'),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Shown above new jobs: why there are none while the wallet is low.
class LowWalletNotice extends StatefulWidget {
  const LowWalletNotice({super.key});

  @override
  State<LowWalletNotice> createState() => _LowWalletNoticeState();
}

class _LowWalletNoticeState extends State<LowWalletNotice> {
  FeeWallet? _wallet;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Quietly: the jobs list below shows any connection problem.
  Future<void> _load() async {
    try {
      final wallet = FeeWallet.fromJson(await api.get('shop/wallet'));
      if (mounted) setState(() => _wallet = wallet);
    } on ApiException {
      // Nothing to show.
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = _wallet;
    if (w == null || !w.on || w.canTakeOrders) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        color: const Color(0xFFFFF3D6),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: const Icon(Icons.account_balance_wallet_outlined, color: Color(0xFFA85B00)),
          title: Text('Your fee wallet has ${rupees(w.balance)}', style: const TextStyle(color: ink, fontWeight: FontWeight.w600)),
          subtitle: Text('Each order costs ${rupees(w.fee)}. Add money or use coins to see new jobs.'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () async {
            await openFeeWallet(context);
            _load();
          },
        ),
      ),
    );
  }
}
