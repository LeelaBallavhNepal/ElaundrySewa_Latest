import 'package:material_ui/material_ui.dart';

import '../ads.dart';
import '../api.dart';
import '../models.dart';
import '../reminders.dart';
import '../state.dart';
import '../ui.dart';
import 'checkout.dart';
import 'notifications.dart';
import 'refer.dart';
import 'report.dart';
import 'rewards.dart';

class AccountView extends StatefulWidget {
  const AccountView({super.key});

  @override
  State<AccountView> createState() => _AccountViewState();
}

class _AccountViewState extends State<AccountView> {
  Wallet? _wallet;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// An admin may have turned Premium on or off since sign-in. Customers also see their coins.
  Future<void> _refresh() async {
    try {
      await session.refresh();
      if (session.account?.role == 'customer') _wallet = await api.wallet();
      if (mounted) setState(() {});
    } on ApiException {
      // The saved details stay on screen.
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final a = session.account;
    if (a == null) return const SizedBox.shrink();
    final customer = a.role == 'customer';
    final wallet = _wallet;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
      if (customer) ...[
        BrandBar(dark: true, actions: [
          NotificationBell(plain: true, onTap: () => _open(const NotificationsScreen())),
          if (wallet != null && wallet.on) CoinPill(balance: wallet.balance, onTap: () => _open(const WalletScreen())),
        ]),
        const SizedBox(height: 18),
      ],
      // Who is signed in.
      Container(
        padding: const EdgeInsets.all(16),
        decoration: softCard(radius: 18),
        child: Row(children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: tealGradient, border: Border.all(color: champagne, width: 2)),
            alignment: Alignment.center,
            child: Text(a.firstName.characters.first.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: ink)),
              for (final line in [a.phone, a.email].where((s) => s.isNotEmpty)) Text(line, style: const TextStyle(color: muted, fontSize: 13.5)),
            ]),
          ),
          if (a.premium) const PremiumBadge(),
        ]),
      ),
      const SizedBox(height: 16),
      MenuCard(children: [
        if (customer) MenuRow(icon: Icons.place_outlined, title: 'Saved addresses', onTap: () => _open(const AddressesScreen())),
        if (customer) MenuRow(icon: Icons.monetization_on_outlined, title: 'Coins & rewards', onTap: () => _open(const WalletScreen())),
        if (customer) MenuRow(icon: Icons.card_giftcard_rounded, title: 'Refer a friend', subtitle: 'Share your code and earn coins', onTap: () => _open(const ReferScreen())),
        if (a.role != 'admin')
          MenuRow(
            icon: Icons.insights_rounded,
            title: 'My reports',
            subtitle: a.premium ? null : 'For Premium clients',
            onTap: () => _open(Scaffold(appBar: AppBar(title: const Text('My reports')), body: const SafeArea(child: ReportView()))),
          ),
        if (customer)
          ListenableBuilder(
            listenable: reminders,
            builder: (context, _) => MenuRow(
              icon: Icons.notifications_outlined,
              title: 'Laundry reminders',
              subtitle: 'A nudge when your clothes may be due for a wash',
              trailing: Switch(
                value: reminders.on,
                onChanged: (v) async {
                  if (!await reminders.turn(on: v) && context.mounted) {
                    showMessage(context, 'Allow notifications for eLaundrySewa in your phone settings first.');
                  }
                },
              ),
            ),
          ),
        // Where the law asks for it (the EEA and UK), customers can change their ad consent at any time.
        if (customer)
          FutureBuilder(
            future: adChoicesNeeded(),
            builder: (context, needed) => needed.data ?? false ? MenuRow(icon: Icons.privacy_tip_outlined, title: 'Ad privacy choices', onTap: showAdChoices) : const SizedBox.shrink(),
          ),
      ]),
      const SizedBox(height: 20),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          foregroundColor: ink,
          side: const BorderSide(color: hairline, width: 1.4),
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: session.signOut,
        icon: const Icon(Icons.logout_rounded),
        label: const Text('Sign out', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    ]);
  }
}


class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});

  @override
  State<AddressesScreen> createState() => _AddressesState();
}

class _AddressesState extends State<AddressesScreen> {
  int _version = 0;
  final _fab = ScrollHider();

  @override
  void dispose() {
    _fab.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final added = await Navigator.push<Address>(context, MaterialPageRoute(builder: (_) => const AddressForm()));
    if (added != null && mounted) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saved addresses')),
      floatingActionButton: _fab.hide(FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('Add address'))),
      body: _fab.listen(LoadedList<Address>(
        key: ValueKey(_version),
        load: api.addresses,
        empty: const EmptyNote(icon: Icons.place_outlined, title: 'No saved addresses'),
        itemBuilder: (context, a, reload) => Card(
          child: ListTile(
            title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${a.full}\n${a.phone}'),
            trailing: IconButton(
              tooltip: 'Remove ${a.label}',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                try {
                  await api.delete('addresses/${a.id}');
                  reload();
                } on ApiException catch (e) {
                  if (context.mounted) showMessage(context, e.message);
                }
              },
            ),
          ),
        ),
      )),
    );
  }
}
