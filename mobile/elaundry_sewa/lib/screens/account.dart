import 'package:material_ui/material_ui.dart';

import '../ads.dart';
import '../api.dart';
import '../app_config.dart';
import '../models.dart';
import '../photos.dart';
import '../reminders.dart';
import '../state.dart';
import '../ui.dart';
import 'checkout.dart';
import 'notifications.dart';
import 'refer.dart';
import 'report.dart';
import 'rewards.dart';
import 'vendor_wallet.dart';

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
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        if (customer) ...[
          BrandBar(
            dark: true,
            actions: [
              NotificationBell(plain: true, onTap: () => _open(const NotificationsScreen())),
              if (wallet != null && wallet.on) CoinPill(balance: wallet.balance, onTap: () => _open(const WalletScreen())),
            ],
          ),
          const SizedBox(height: 18),
        ],
        // Who is signed in, on the brand's teal.
        TealCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Row(
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(colors: [Color(0xFF1C7A75), navy], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  border: Border.all(color: champagne, width: 2.2),
                ),
                alignment: Alignment.center,
                child: Text(
                  a.firstName.characters.first.toUpperCase(),
                  style: const TextStyle(color: brandYellow, fontSize: 26, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            a.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19, color: Colors.white),
                          ),
                        ),
                        if (a.premium) ...[const SizedBox(width: 8), const PremiumBadge()],
                      ],
                    ),
                    const SizedBox(height: 2),
                    for (final line in [a.phone, a.email].where((s) => s.isNotEmpty))
                      Text(line, style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 13.5)),
                    if (a.role == 'servicer' && a.approved) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.fromLTRB(6, 3, 10, 3),
                        decoration: BoxDecoration(color: const Color(0xFFE3F4EA), borderRadius: BorderRadius.circular(12)),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified_rounded, size: 16, color: Color(0xFF16A34A)),
                            SizedBox(width: 4),
                            Text(
                              'Verified partner',
                              style: TextStyle(color: Color(0xFF16794A), fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        MenuCard(
          children: [
            if (customer) MenuRow(icon: Icons.place_outlined, title: 'Saved addresses', onTap: () => _open(const AddressesScreen())),
            if (customer) MenuRow(icon: Icons.monetization_on_outlined, title: 'Coins & rewards', onTap: () => _open(const WalletScreen())),
            if (customer)
              MenuRow(
                icon: Icons.card_giftcard_rounded,
                title: 'Refer a friend',
                subtitle: 'Share your code and earn coins',
                onTap: () => _open(const ReferScreen()),
              ),
            if (a.role == 'servicer') ...[
              MenuRow(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Wallet',
                subtitle: 'Balance, withdrawals and coins',
                onTap: () => _open(const FeeWalletScreen()),
              ),
              MenuRow(
                icon: Icons.account_balance_outlined,
                title: 'Payout details',
                subtitle: 'Bank, UPI and settlement info',
                onTap: () => editPayout(context),
              ),
            ],
            if (a.role != 'admin')
              MenuRow(
                icon: Icons.insights_rounded,
                title: 'My reports',
                subtitle: a.premium ? null : 'For Premium clients',
                onTap: () => _open(
                  Scaffold(
                    appBar: AppBar(title: const Text('My reports')),
                    body: const SafeArea(child: ReportView()),
                  ),
                ),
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
            // Shown once an admin sets a support email or phone (Home, Support and ads).
            ListenableBuilder(
              listenable: appConfig,
              builder: (context, _) => appConfig.hasSupport
                  ? MenuRow(icon: Icons.headset_mic_outlined, title: 'Support', subtitle: 'Get help with an order or your account', onTap: contactSupport)
                  : const SizedBox.shrink(),
            ),
            // Where the law asks for it (the EEA and UK), customers can change their ad consent at any time.
            if (customer)
              FutureBuilder(
                future: adChoicesNeeded(),
                builder: (context, needed) => needed.data ?? false
                    ? MenuRow(icon: Icons.privacy_tip_outlined, title: 'Ad privacy choices', onTap: showAdChoices)
                    : const SizedBox.shrink(),
              ),
          ],
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            foregroundColor: const Color(0xFFC2412D),
            side: const BorderSide(color: hairline, width: 1.4),
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: session.signOut,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Sign out', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});

  @override
  State<AddressesScreen> createState() => _AddressesState();
}

class _AddressesState extends State<AddressesScreen> {
  late Future<List<Address>> _addresses = api.addresses();

  void _reload() => setState(() {
    _addresses = api.addresses();
  });

  Future<void> _edit([Address? address]) async {
    final saved = await Navigator.push<Address>(context, MaterialPageRoute(builder: (_) => AddressForm(editing: address)));
    if (saved != null && mounted) _reload();
  }

  Future<void> _remove(Address a) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${a.label}?'),
        content: const Text('Orders already placed keep their address.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await api.delete('addresses/${a.id}');
      _reload();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pageGrey,
      appBar: AppBar(title: const Text('Saved addresses'), backgroundColor: pageGrey),
      body: FutureBuilder<List<Address>>(
        future: _addresses,
        builder: (context, snap) {
          if (snap.hasError) {
            final e = snap.error;
            return ErrorNote(message: e is ApiException ? e.message : 'Could not load your addresses.', onRetry: _reload);
          }
          if (!snap.hasData) return const PageLoader();
          final list = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              for (final (i, a) in list.indexed) AddressCard(address: a, isDefault: i == 0, onEdit: () => _edit(a), onDelete: () => _remove(a)),
              // The board's invitation to add more, with the map pin.
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
                child: Column(
                  children: [
                    const Photo(Photos.pin, size: 150),
                    const SizedBox(height: 8),
                    Text(
                      list.isEmpty ? 'Add your first address' : 'Add more addresses',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: ink),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Save multiple pickup and delivery addresses for faster checkout.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 14.5, height: 1.4),
                    ),
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                      onPressed: _edit,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add address', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A saved address: its label (and Default for the first), the address, and Edit and Delete underneath.
class AddressCard extends StatelessWidget {
  const AddressCard({super.key, required this.address, required this.isDefault, required this.onEdit, required this.onDelete});
  final Address address;
  final bool isDefault;
  final VoidCallback onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final a = address;
    final icon = switch (a.label) {
      'Work' => Icons.work_outline_rounded,
      'Other' => Icons.place_outlined,
      _ => Icons.home_outlined,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: glassCard(),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: const Color(0xFFFBF1DD), borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: deepGold, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            a.label,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5, color: ink),
                          ),
                          if (isDefault) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: const Color(0xFFE3F4EA), borderRadius: BorderRadius.circular(10)),
                              child: const Text(
                                'Default',
                                style: TextStyle(color: Color(0xFF16794A), fontWeight: FontWeight.w700, fontSize: 11.5),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(a.full, style: const TextStyle(color: Color(0xFF3B4656), fontSize: 13.5, height: 1.4)),
                      if (a.phone.isNotEmpty) Text(a.phone, style: const TextStyle(color: muted, fontSize: 13)),
                    ],
                  ),
                ),
                const Icon(Icons.location_on_outlined, color: deepGold),
              ],
            ),
          ),
          const Divider(height: 1, color: hairline),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: ink),
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    label: const Text('Edit'),
                  ),
                ),
                const VerticalDivider(width: 1, indent: 10, endIndent: 10, color: hairline),
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: const Color(0xFFC2412D)),
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    label: const Text('Delete'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
