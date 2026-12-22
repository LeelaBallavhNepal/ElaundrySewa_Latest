import 'package:material_ui/material_ui.dart';

import '../ads.dart';
import '../api.dart';
import '../models.dart';
import '../reminders.dart';
import '../state.dart';
import '../ui.dart';
import 'checkout.dart';
import 'refer.dart';
import 'report.dart';
import 'rewards.dart';

class AccountView extends StatefulWidget {
  const AccountView({super.key});

  @override
  State<AccountView> createState() => _AccountViewState();
}

class _AccountViewState extends State<AccountView> {
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// An admin may have turned Premium on or off since sign-in.
  Future<void> _refresh() async {
    try {
      await session.refresh();
      if (mounted) setState(() {});
    } on ApiException {
      // The saved details stay on screen.
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = session.account;
    if (a == null) return const SizedBox.shrink();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: CircleAvatar(
            radius: 26,
            backgroundColor: brandBlue,
            child: Text(a.firstName.characters.first.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 20)),
          ),
          title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          subtitle: Text([a.email, a.phone].where((s) => s.isNotEmpty).join('\n')),
          trailing: a.premium ? const PremiumBadge() : null,
        ),
      ),
      if (a.role != 'admin')
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const Icon(Icons.insights_rounded),
            title: const Text('My reports'),
            subtitle: a.premium ? null : const Text('For Premium clients'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(appBar: AppBar(title: const Text('My reports')), body: const SafeArea(child: ReportView())),
              ),
            ),
          ),
        ),
      if (a.role == 'customer')
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const Icon(Icons.place_outlined),
            title: const Text('Saved addresses'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddressesScreen())),
          ),
        ),
      if (a.role == 'customer') ...[
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const Icon(Icons.monetization_on_outlined),
            title: const Text('Coins and rewards'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const Icon(Icons.group_add_outlined),
            title: const Text('Refer a friend'),
            subtitle: const Text('Share your code and earn coins'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReferScreen())),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListenableBuilder(
            listenable: reminders,
            builder: (context, _) => SwitchListTile(
              secondary: const Icon(Icons.notifications_outlined),
              title: const Text('Laundry reminders'),
              subtitle: const Text('A nudge when your clothes may be due for a wash'),
              value: reminders.on,
              onChanged: (v) async {
                if (!await reminders.turn(on: v) && context.mounted) {
                  showMessage(context, 'Allow notifications for eLaundrySewa in your phone settings first.');
                }
              },
            ),
          ),
        ),
      ],
      // Where the law asks for it (the EEA and UK), customers can change their ad consent at any time.
      if (a.role == 'customer')
        FutureBuilder(
          future: adChoicesNeeded(),
          builder: (context, needed) => needed.data ?? false
              ? Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text('Ad privacy choices'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: showAdChoices,
                  ),
                )
              : const SizedBox.shrink(),
        ),
      OutlinedButton.icon(onPressed: session.signOut, icon: const Icon(Icons.logout_rounded), label: const Text('Sign out')),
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

  Future<void> _add() async {
    final added = await Navigator.push<Address>(context, MaterialPageRoute(builder: (_) => const AddressForm()));
    if (added != null && mounted) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saved addresses')),
      floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('Add address')),
      body: LoadedList<Address>(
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
      ),
    );
  }
}
