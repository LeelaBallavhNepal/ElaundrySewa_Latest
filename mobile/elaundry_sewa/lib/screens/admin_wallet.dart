import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'vendor_wallet.dart';

/// The admin's view of laundry fee wallets, coin rules and online payouts through Razorpay Route.
class WalletAdminScreen extends StatelessWidget {
  const WalletAdminScreen({super.key, this.withdrawals = false});

  /// Opens on the withdrawals waiting to be paid.
  final bool withdrawals;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 5,
    initialIndex: withdrawals ? 0 : 1,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Laundry wallets'),
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(text: 'Withdrawals'),
            Tab(text: 'Rules'),
            Tab(text: 'Laundries'),
            Tab(text: 'History'),
            Tab(text: 'Route payouts'),
          ],
        ),
      ),
      body: const TabBarView(children: [WithdrawalsAdmin(), _Rules(), _Laundries(), _History(), _Payouts()]),
    ),
  );
}

/// Laundries asking to be paid. The admin pays from the bank or UPI app, then marks it paid with the reference (UTR).
class WithdrawalsAdmin extends StatefulWidget {
  const WithdrawalsAdmin({super.key});

  @override
  State<WithdrawalsAdmin> createState() => _WithdrawalsAdminState();
}

class _WithdrawalsAdminState extends State<WithdrawalsAdmin> {
  late Future<dynamic> _data = api.get('admin/wallet/withdrawals');

  Future<void> _decide(Json w, {required bool paid}) async {
    final reference = await askText(
      context,
      title: paid ? 'Paid ${rupees(w['amount'])} to ${w['laundry']}?' : 'Turn down ${rupees(w['amount'])}?',
      label: paid ? 'Payment reference (UTR)' : 'Reason, shown to the laundry',
      action: paid ? 'Mark paid' : 'Turn down',
    );
    if (reference == null) return;
    try {
      final list = await api.post('admin/wallet/withdrawals/${w['id']}/${paid ? 'paid' : 'reject'}', {'reference': reference});
      if (mounted) setState(() => _data = Future.value(list));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ErrorNote(
          message: '${snapshot.error}',
          onRetry: () => setState(() {
            _data = api.get('admin/wallet/withdrawals');
          }),
        );
      }
      if (!snapshot.hasData) return const PageLoader();
      final list = snapshot.data as List;
      if (list.isEmpty) {
        return const EmptyNote(icon: Icons.account_balance_outlined, title: 'No withdrawals yet', detail: 'Laundries ask here to be paid their wallet money.');
      }
      return RefreshIndicator(
        onRefresh: () async => setState(() {
          _data = api.get('admin/wallet/withdrawals');
        }),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final w in list)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              w['laundry'],
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ink),
                            ),
                          ),
                          Text(
                            rupees(w['amount']),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: ink),
                          ),
                        ],
                      ),
                      Text(
                        'Asked ${DateFormat('d MMM, h:mm a').format(DateTime.parse(w['requestedAt']))}',
                        style: const TextStyle(color: muted, fontSize: 12.5),
                      ),
                      const SizedBox(height: 10),
                      if (w['upi'] != null) SelectableText('UPI: ${w['upi']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (w['accountNumber'] != null)
                        SelectableText(
                          '${w['accountName']}\nA/c ${w['accountNumber']} · IFSC ${w['ifsc']}',
                          style: const TextStyle(fontWeight: FontWeight.w600, height: 1.4),
                        ),
                      const SizedBox(height: 10),
                      if (w['status'] == 'Requested')
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton(onPressed: () => _decide(w, paid: true), child: const Text('Mark paid')),
                            ),
                            const SizedBox(width: 8),
                            TextButton(onPressed: () => _decide(w, paid: false), child: const Text('Turn down')),
                          ],
                        )
                      else
                        Text(
                          w['status'] == 'Paid' ? 'Paid · ref ${w['reference']}' : 'Turned down · ${w['reference']}',
                          style: TextStyle(color: w['status'] == 'Paid' ? const Color(0xFF1B7F4B) : muted, fontWeight: FontWeight.w600),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _Rules extends StatefulWidget {
  const _Rules();

  @override
  State<_Rules> createState() => _RulesState();
}

class _RulesState extends State<_Rules> {
  late Future<dynamic> _settings = api.get('admin/wallet/settings');

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _settings,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const PageLoader();
      if (snapshot.hasError) {
        return ErrorNote(
          message: '${snapshot.error}',
          onRetry: () => setState(() {
            _settings = api.get('admin/wallet/settings');
          }),
        );
      }
      return WalletRulesForm(snapshot.data);
    },
  );
}

class WalletRulesForm extends StatefulWidget {
  const WalletRulesForm(this.settings, {super.key});
  final Json settings;

  @override
  State<WalletRulesForm> createState() => _WalletRulesFormState();
}

class _WalletRulesFormState extends State<WalletRulesForm> {
  final _form = GlobalKey<FormState>();
  late Json _s = widget.settings;
  late bool _on = _s['on'];
  late final _rate = TextEditingController(text: '${_s['coinsPerRupee']}');
  late final _cap = TextEditingController(text: '${_s['maxCoinRupeesPerDay']}');
  late final _min = TextEditingController(text: '${_s['minTopUp']}');
  late final _max = TextEditingController(text: '${_s['maxTopUp']}');

  @override
  void dispose() {
    for (final c in [_rate, _cap, _min, _max]) {
      c.dispose();
    }
    super.dispose();
  }

  String? Function(String?) _whole(int least, int most) => (v) {
    final n = int.tryParse(v!.trim());
    return n != null && n >= least && n <= most ? null : 'Enter a whole number from $least to $most';
  };

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (int.parse(_min.text.trim()) > int.parse(_max.text.trim())) {
      showMessage(context, "The smallest top-up can't be more than the largest.");
      return;
    }
    FocusScope.of(context).unfocus();
    final saved = await api.post('admin/wallet/settings', {
      'on': _on,
      'coinsPerRupee': int.parse(_rate.text.trim()),
      'maxCoinRupeesPerDay': int.parse(_cap.text.trim()),
      'minTopUp': int.parse(_min.text.trim()),
      'maxTopUp': int.parse(_max.text.trim()),
    });
    if (!mounted) return;
    setState(() => _s = saved);
    showMessage(context, 'Saved.');
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 18);
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Laundries hold ${rupees(_s['held'])} in their wallets. Fees paid from wallets this month: ${rupees(_s['feesThisMonth'])}.',
                style: const TextStyle(height: 1.4),
              ),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Use the fee wallet'),
            subtitle: Text(
              'Laundries pay the platform fee (${rupees(_s['fee'])} per order, set on the Fees screen) from their wallet when they '
              'accept a cash order. With too little in the wallet they get no new orders.',
            ),
            value: _on,
            onChanged: (v) => setState(() => _on = v),
          ),
          gap,
          TextFormField(
            controller: _rate,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Coins for ₹1 in the wallet', helperText: 'For example 100 coins = ₹1.'),
            validator: _whole(1, 100000),
          ),
          gap,
          TextFormField(
            controller: _cap,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Most a laundry can get from coins in a day', prefixText: '₹ '),
            validator: _whole(0, 1000),
          ),
          gap,
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _min,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Smallest top-up', prefixText: '₹ '),
                  validator: _whole(1, 100000),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _max,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Largest top-up', prefixText: '₹ '),
                  validator: _whole(1, 100000),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          BusyButton(label: 'Save', onPressed: _save),
        ],
      ),
    );
  }
}

class LaundryBalance {
  LaundryBalance.fromJson(Json j) : id = j['id'], name = j['name'], balance = j['balance'], routeAccount = j['routeAccount'];
  final String id, name;
  final num balance;
  final String? routeAccount;
}

class _Laundries extends StatefulWidget {
  const _Laundries();

  @override
  State<_Laundries> createState() => _LaundriesState();
}

class _LaundriesState extends State<_Laundries> {
  int _loads = 0;

  @override
  Widget build(BuildContext context) => LoadedList<LaundryBalance>(
    key: ValueKey(_loads),
    load: () async => [for (final l in await api.get('admin/wallet/balances')) LaundryBalance.fromJson(l)],
    empty: const EmptyNote(icon: Icons.local_laundry_service_outlined, title: 'No approved laundries yet'),
    itemBuilder: (context, l, reload) => Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(l.routeAccount == null ? 'No Razorpay linked account' : 'Linked account ${l.routeAccount}'),
        trailing: Text(
          rupees(l.balance),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink),
        ),
        onTap: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => LaundryWalletScreen(laundry: l)));
          if (mounted) setState(() => _loads++);
        },
      ),
    ),
  );
}

/// One laundry: add or take money by hand, set its Razorpay linked account, and see its history.
class LaundryWalletScreen extends StatefulWidget {
  const LaundryWalletScreen({super.key, required this.laundry});
  final LaundryBalance laundry;

  @override
  State<LaundryWalletScreen> createState() => _LaundryWalletScreenState();
}

class _LaundryWalletScreenState extends State<LaundryWalletScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController(), _note = TextEditingController();
  late final _account = TextEditingController(text: widget.laundry.routeAccount ?? '');
  late num _balance = widget.laundry.balance;
  int _loads = 0;

  @override
  void dispose() {
    for (final c in [_amount, _note, _account]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _adjust() async {
    if (!_form.currentState!.validate()) return;
    final amount = num.parse(_amount.text.trim());
    final sure = await confirm(
      context,
      title: '${amount > 0 ? 'Add' : 'Take'} ${rupees(amount.abs())}?',
      text: '${amount > 0 ? 'Adds to' : 'Takes from'} ${widget.laundry.name}\'s fee wallet. It shows in their history with your note.',
      action: amount > 0 ? 'Add' : 'Take',
    );
    if (!sure) return;
    final result = await api.post('admin/wallet/adjust', {'laundryId': widget.laundry.id, 'amount': amount, 'note': _note.text.trim()});
    if (!mounted) return;
    setState(() {
      _balance = result['balance'];
      _amount.clear();
      _note.clear();
      _loads++;
    });
  }

  Future<void> _saveAccount() async {
    final account = _account.text.trim();
    if (account.isNotEmpty && !RegExp(r'^acc_[A-Za-z0-9]{6,30}$').hasMatch(account)) {
      showMessage(context, 'Enter the linked account id from Razorpay, starting with acc_.');
      return;
    }
    await api.post('admin/wallet/route/${widget.laundry.id}', {'account': account.isEmpty ? null : account});
    if (mounted) showMessage(context, account.isEmpty ? 'Linked account removed.' : 'Linked account saved.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.laundry.name)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Balance ${rupees(_balance)}',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ink),
        ),
        const SectionTitle('Add or take money'),
        Form(
          key: _form,
          child: Column(
            children: [
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ ', helperText: 'Use a minus sign to take money, for example -20.'),
                validator: (v) {
                  final n = num.tryParse(v!.trim());
                  return n != null && n != 0 && n.abs() <= 100000 ? null : 'Enter an amount other than 0, up to 100000';
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'What it is for', hintText: 'Cash paid at the office'),
                validator: (v) => v!.trim().length >= 2 ? null : 'Say what it is for',
              ),
              BusyButton(label: 'Save', onPressed: _adjust),
            ],
          ),
        ),
        const SectionTitle('Razorpay Route'),
        const Text("This laundry's share of orders paid online goes to this linked account when an order is delivered.", style: TextStyle(color: muted)),
        const SizedBox(height: 10),
        TextFormField(
          controller: _account,
          decoration: const InputDecoration(labelText: 'Linked account id', hintText: 'acc_...'),
        ),
        const SizedBox(height: 10),
        BusyButton(label: 'Save linked account', tonal: true, onPressed: _saveAccount),
        const SectionTitle('History'),
        _Entries(key: ValueKey(_loads), path: 'admin/wallet/entries?laundry=${Uri.encodeQueryComponent(widget.laundry.id)}', shrink: true),
      ],
    ),
  );
}

class _History extends StatelessWidget {
  const _History();

  @override
  Widget build(BuildContext context) => const _Entries(path: 'admin/wallet/entries');
}

class _Entries extends StatelessWidget {
  const _Entries({super.key, required this.path, this.shrink = false});
  final String path;
  final bool shrink;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: api.get(path),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(24), child: PageLoader());
      if (snapshot.hasError) return Text('${snapshot.error}', style: const TextStyle(color: muted));
      final lines = [for (final e in snapshot.data) WalletLine.fromJson(e)];
      if (lines.isEmpty) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Nothing yet.', style: TextStyle(color: muted)),
        );
      }
      return ListView(
        shrinkWrap: shrink,
        physics: shrink ? const NeverScrollableScrollPhysics() : null,
        padding: shrink ? EdgeInsets.zero : const EdgeInsets.all(16),
        children: [for (final l in lines) WalletLineTile(l, showLaundry: !shrink)],
      );
    },
  );
}

class _Payouts extends StatefulWidget {
  const _Payouts();

  @override
  State<_Payouts> createState() => _PayoutsState();
}

class _PayoutsState extends State<_Payouts> {
  late Future<dynamic> _data = api.get('admin/wallet/transfers');

  void _reload() => setState(() {
    _data = api.get('admin/wallet/transfers');
  });

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const PageLoader();
      if (snapshot.hasError) return ErrorNote(message: '${snapshot.error}', onRetry: _reload);
      final Json d = snapshot.data;
      final list = d['transfers'] as List;
      return RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              d['on'] == true
                  ? "For orders paid online, each laundry's share goes to its Razorpay linked account when the order is delivered."
                  : 'Razorpay Route is off on the server, so shares are noted here but not sent yet.',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 8),
            if (list.isEmpty) const Text('No orders paid online have been delivered yet.', style: TextStyle(color: muted)),
            for (final t in list)
              Card(
                child: ListTile(
                  title: Text('${t['order']} · ${t['laundry']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    [
                      switch (t['status']) {
                        'Sent' => 'Sent ${t['sentAt'] == null ? '' : DateFormat('d MMM, h:mm a').format(DateTime.parse(t['sentAt']))}',
                        'Failed' => 'Failed: ${t['error'] ?? 'Razorpay refused it'}',
                        _ => t['account'] == null ? 'Waiting for a linked account' : 'Waiting to be sent',
                      },
                    ].join(),
                  ),
                  trailing: t['status'] == 'Failed'
                      ? TextButton(
                          onPressed: () async {
                            try {
                              await api.post('admin/wallet/transfers/${t['orderId']}/retry');
                            } on ApiException catch (e) {
                              if (context.mounted) showMessage(context, e.message);
                            }
                            _reload();
                          },
                          child: const Text('Try again'),
                        )
                      : Text(
                          rupees(t['amount']),
                          style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
                        ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
