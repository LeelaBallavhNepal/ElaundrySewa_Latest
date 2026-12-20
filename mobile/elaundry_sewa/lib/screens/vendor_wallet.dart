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
        entries = [for (final e in j['entries']) WalletLine.fromJson(e)];
  final bool on, canTakeOrders, topUpReady, rewardsOn;
  final num balance, fee;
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
        'OrderFee' => 'Fee for ${order ?? 'an order'}',
        'FeeReturned' => 'Fee back for ${order ?? 'a cancelled order'}',
        _ => note ?? 'Changed by eLaundrySewa',
      };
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

  @override
  Widget build(BuildContext context) {
    final w = _wallet, c = _coins;
    return Scaffold(
      appBar: AppBar(title: const Text('Fee wallet')),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : w == null || c == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
                    WalletCard(wallet: w),
                    const SizedBox(height: 12),
                    if (!w.on)
                      const Text('The fee wallet is not in use yet. You get orders as usual.', style: TextStyle(color: muted))
                    else ...[
                      if (w.topUpReady) BusyButton(label: 'Add money', icon: Icons.add_rounded, onPressed: _topUp),
                      if (!w.topUpReady) const Text('Online top-ups are not ready yet. Contact eLaundrySewa to add money.', style: TextStyle(color: muted)),
                      if (_waiting != null) ...[
                        const SizedBox(height: 8),
                        BusyButton(label: "I've paid, check now", tonal: true, onPressed: () => _check()),
                      ],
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
                            c.canSpin ? () => _open(SpinScreen(c.prizes)) : null),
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

/// The balance and how many orders it pays for.
class WalletCard extends StatelessWidget {
  const WalletCard({super.key, required this.wallet});
  final FeeWallet wallet;

  @override
  Widget build(BuildContext context) {
    final w = wallet;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: w.canTakeOrders ? const [brandTeal, brandBlue] : const [Color(0xFFC2410C), Color(0xFF9A3412)]),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(children: [
        const Icon(Icons.account_balance_wallet_rounded, color: brandYellow, size: 48),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(rupees(w.balance), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
            Text(
              !w.on
                  ? 'Not in use yet'
                  : w.canTakeOrders
                      ? '${rupees(w.fee)} per order. Enough for ${w.ordersLeft ?? 'all'} ${w.ordersLeft == 1 ? 'order' : 'orders'}.'
                      : 'Add at least ${rupees(w.fee - w.balance)} to get new orders. Each order costs ${rupees(w.fee)}.',
              style: const TextStyle(color: Colors.white),
            ),
          ]),
        ),
      ]),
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
