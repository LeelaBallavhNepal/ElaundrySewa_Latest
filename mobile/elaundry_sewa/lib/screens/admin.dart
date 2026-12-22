import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../notifications.dart';
import '../push.dart';
import '../state.dart';
import '../ui.dart';
import 'account.dart';
import 'admin_wallet.dart';
import 'counter.dart';
import 'dashboard.dart';
import 'donations_admin.dart';
import 'notifications.dart';
import 'offers_admin.dart';
import 'picks_admin.dart';
import 'problems.dart';
import 'referrals_admin.dart';
import 'report.dart';

class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;
  bool _laundries = false;
  StreamSubscription<AppNote>? _opens;

  @override
  void initState() {
    super.initState();
    notes.start();
    push.start();
    // A new laundry waiting for approval opens the laundry list.
    _opens = notes.opens.listen((n) {
      if (!mounted) return;
      Navigator.popUntil(context, (route) => route.isFirst);
      if (n.action == 'approvals') _openClients(laundries: true);
      if (n.action == 'problems') Navigator.push(context, MaterialPageRoute(builder: (_) => const ProblemsListScreen(base: 'admin/problems')));
    });
  }

  @override
  void dispose() {
    _opens?.cancel();
    super.dispose();
  }

  void _openClients({required bool laundries}) => setState(() {
        _laundries = laundries;
        _tab = 2;
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _tab == 4
          ? null
          : AppBar(
              // The dashboard's coloured zone starts under the title.
              backgroundColor: _tab == 0 ? dashTop : null,
              foregroundColor: _tab == 0 ? Colors.white : null,
              titleTextStyle: _tab == 0 ? const TextStyle(fontFamily: brandFont, color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700) : null,
              title: Text(const ['Admin dashboard', 'Reports', 'Clients', 'Fees and margin'][_tab]),
              actions: [
                IconButton(
                  tooltip: 'Reported problems',
                  icon: const Icon(Icons.report_problem_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProblemsListScreen(base: 'admin/problems'))),
                ),
                IconButton(
                  tooltip: 'Shopping picks and ads',
                  icon: const Icon(Icons.shopping_bag_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PicksAdminScreen())),
                ),
                IconButton(
                  tooltip: 'Donations',
                  icon: const Icon(Icons.volunteer_activism_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DonationsAdminScreen())),
                ),
                IconButton(
                  tooltip: 'Referrals',
                  icon: const Icon(Icons.group_add_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReferralsAdminScreen())),
                ),
                IconButton(
                  tooltip: 'Offers and ads',
                  icon: const Icon(Icons.campaign_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OffersAdminScreen())),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Transform.scale(
                    scale: .85,
                    child: NotificationBell(light: _tab == 0, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen(laundry: true)))),
                  ),
                ),
              ],
            ),
      body: SafeArea(child: switch (_tab) {
          0 => AdminDashboard(openReports: () => setState(() => _tab = 1), openClients: _openClients),
          1 => const ReportView(),
          2 => _Clients(laundries: _laundries),
          3 => const _Fees(),
          _ => const AccountView(),
        },
      ),
      bottomNavigationBar: PillNavBar(
        selected: _tab,
        background: _tab == 0 ? Colors.white : pageGrey,
        dark: true,
        onSelected: (i) => setState(() => _tab = i),
        items: const [
          PillNavItem(Icons.dashboard_outlined, Icons.dashboard_rounded, 'Dashboard'),
          PillNavItem(Icons.insights_outlined, Icons.insights_rounded, 'Reports'),
          PillNavItem(Icons.groups_outlined, Icons.groups_rounded, 'Clients'),
          PillNavItem(Icons.percent_outlined, Icons.percent_rounded, 'Fees'),
          PillNavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Account'),
        ],
      ),
    );
  }
}

class Client {
  Client.fromJson(Json j)
      : id = j['id'],
        name = j['name'],
        email = j['email'] ?? '',
        needsPassword = j['needsPassword'],
        phone = j['phone'] ?? '',
        laundry = j['laundry'],
        active = j['active'],
        premium = j['premium'],
        margin = (j['marginPercent'] as num?)?.toDouble(),
        orders = j['orders'],
        total = (j['total'] as num).toDouble();
  final String id, name, email, phone;

  /// Registered at a laundry's counter and has not created a password yet.
  final bool needsPassword;
  final bool laundry, active, premium;
  final double? margin;
  final int orders;
  final double total;

  String get status => laundry ? (active ? 'Approved' : 'Not approved') : (active ? 'Active' : 'Blocked');
}

class _Clients extends StatefulWidget {
  const _Clients({required this.laundries});
  final bool laundries;

  @override
  State<_Clients> createState() => _ClientsState();
}

class _ClientsState extends State<_Clients> {
  late String _type = widget.laundries ? 'laundry' : 'customer';
  String _search = '';

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Column(children: [
          SegmentedButton<String>(
            expandedInsets: EdgeInsets.zero,
            segments: const [ButtonSegment(value: 'customer', label: Text('Customers')), ButtonSegment(value: 'laundry', label: Text('Laundries'))],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            textInputAction: TextInputAction.search,
            onSubmitted: (s) => setState(() => _search = s.trim()),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search name, email or phone'),
          ),
        ]),
      ),
      Expanded(
        child: LoadedList<Client>(
          key: ValueKey('$_type $_search'),
          load: () async => [
            for (final c in await api.get('admin/clients?type=$_type&search=${Uri.encodeQueryComponent(_search)}')) Client.fromJson(c),
          ],
          empty: const EmptyNote(icon: Icons.person_search_outlined, title: 'No clients found'),
          itemBuilder: (context, c, reload) => Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(color: Color(0xFFF2F4F8), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Icon(c.laundry ? Icons.storefront_outlined : Icons.person_outline_rounded, color: midnight, size: 22),
              ),
              title: Row(children: [
                Flexible(child: Text(c.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                if (c.premium) const Padding(padding: EdgeInsets.only(left: 8), child: PremiumBadge()),
              ]),
              subtitle: Text('${c.email.isEmpty ? c.phone : c.email}\n${c.status} · ${c.orders} delivered · ${rupees(c.total)}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ClientScreen(client: c)));
                if (saved ?? false) reload();
              },
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Null when the text isn't a number from 0 to [most].
double? readNumber(String text, double most) {
  final n = double.tryParse(text.trim());
  return n == null || !n.isFinite || n < 0 || n > most ? null : n;
}

String plain(num n) => n == n.roundToDouble() ? '${n.round()}' : '$n';

class ClientScreen extends StatefulWidget {
  const ClientScreen({super.key, required this.client});
  final Client client;

  @override
  State<ClientScreen> createState() => _ClientScreenState();
}

class _ClientScreenState extends State<ClientScreen> {
  late final Client c = widget.client;
  late bool _active = c.active, _premium = c.premium;
  late final _margin = TextEditingController(text: c.margin == null ? '' : plain(c.margin!));
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _margin.dispose();
    super.dispose();
  }

  Future<void> _invite() async {
    final invite = await api.post('admin/clients/${c.id}/invite');
    if (mounted) await Navigator.push(context, MaterialPageRoute(builder: (_) => MessageScreen(title: 'Password link', message: invite['message'])));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await api.post('admin/clients/${c.id}', {
      'active': _active,
      'premium': _premium,
      'marginPercent': _margin.text.trim().isEmpty ? null : readNumber(_margin.text, 50),
    });
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(c.name)),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText('${c.email}\n${c.phone}\n${c.orders} delivered, ${rupees(c.total)}', style: const TextStyle(height: 1.5)),
            ),
          ),
          Card(
            child: Column(children: [
              SwitchListTile(
                title: Text(c.laundry ? 'Approved' : 'Active'),
                subtitle: Text(c.laundry ? 'Can see and accept jobs' : 'Turn off to block this customer and sign them out'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              SwitchListTile(
                title: const Text('Premium'),
                subtitle: const Text('Can see reports about their own orders'),
                value: _premium,
                onChanged: (v) => setState(() => _premium = v),
              ),
            ]),
          ),
          if (c.laundry) ...[
            const SizedBox(height: 8),
            TextFormField(
              controller: _margin,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Margin for this laundry (optional)',
                suffixText: '%',
                helperText: 'Leave empty to use the default margin.',
              ),
              validator: (v) => v!.trim().isEmpty || readNumber(v, 50) != null ? null : 'Enter a number from 0 to 50',
            ),
          ],
          const SizedBox(height: 20),
          BusyButton(label: 'Save', onPressed: _save),
          if (c.needsPassword && c.active) ...[
            const SizedBox(height: 24),
            const Text("This customer hasn't created a password yet.", style: TextStyle(color: muted)),
            const SizedBox(height: 8),
            BusyButton(label: 'Get a password link', onPressed: _invite),
          ],
        ]),
      ),
    );
  }
}

class _Fees extends StatefulWidget {
  const _Fees();

  @override
  State<_Fees> createState() => _FeesState();
}

class _FeesState extends State<_Fees> {
  late Future<dynamic> _settings = api.get('admin/settings');

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _settings,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) {
            return ErrorNote(message: '${snapshot.error}', onRetry: () => setState(() => _settings = api.get('admin/settings')));
          }
          return FeesForm(snapshot.data);
        },
      );
}

class FeesForm extends StatefulWidget {
  const FeesForm(this.settings, {super.key});
  final Json settings;

  @override
  State<FeesForm> createState() => _FeesFormState();
}

class _FeesFormState extends State<FeesForm> {
  final _form = GlobalKey<FormState>();
  late final _platform = TextEditingController(text: plain(widget.settings['platformFee']));
  late final _delivery = TextEditingController(text: plain(widget.settings['deliveryFee']));
  late final _margin = TextEditingController(text: plain(widget.settings['marginPercent']));

  @override
  void dispose() {
    for (final c in [_platform, _delivery, _margin]) {
      c.dispose();
    }
    super.dispose();
  }

  String? Function(String?) _whole(double most) =>
      (v) => readNumber(v!, most) != null && int.tryParse(v.trim()) != null ? null : 'Enter whole rupees, from 0 to ${plain(most)}';

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await api.post('admin/settings', {
      'platformFee': int.parse(_platform.text.trim()),
      'deliveryFee': int.parse(_delivery.text.trim()),
      'marginPercent': readNumber(_margin.text, 50),
    });
    if (mounted) showMessage(context, 'Saved. New orders use these fees.');
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 18);
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        TextFormField(
          controller: _platform,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Platform fee per order',
            prefixText: '₹ ',
            helperText: "Added to the customer's total. Yours to keep.",
          ),
          validator: _whole(1000),
        ),
        gap,
        TextFormField(
          controller: _delivery,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Pickup and delivery fee',
            prefixText: '₹ ',
            helperText: "Added to the customer's total. Goes to the laundry.",
          ),
          validator: _whole(5000),
        ),
        gap,
        TextFormField(
          controller: _margin,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Margin (optional)',
            suffixText: '%',
            helperText: "Your share of the clothes amount, taken from the laundry. The customer's price stays the same. Use 0 for no margin.",
            helperMaxLines: 3,
          ),
          validator: (v) => readNumber(v!, 50) != null ? null : 'Enter a number from 0 to 50',
        ),
        const SizedBox(height: 24),
        BusyButton(label: 'Save', onPressed: _save),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletAdminScreen())),
          icon: const Icon(Icons.account_balance_wallet_outlined),
          label: const Text('Laundry wallets, coins and payouts'),
        ),
      ]),
    );
  }
}
