import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';

/// For admins: old clothes donated with pickups, by laundry, the coins they earn, and interest in coming-soon features.
class DonationsAdminScreen extends StatefulWidget {
  const DonationsAdminScreen({super.key});

  @override
  State<DonationsAdminScreen> createState() => _DonationsAdminScreenState();
}

class _DonationsAdminScreenState extends State<DonationsAdminScreen> {
  final _form = GlobalKey<FormState>();
  final _coins = TextEditingController();
  Json? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _coins.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await api.get('admin/donations');
      if (!mounted) return;
      setState(() => _data = data);
      _coins.text = '${data['coinsPerPiece']}';
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final data = await api.post('admin/donations/settings', {'coinsPerPiece': int.parse(_coins.text.trim())});
    if (!mounted) return;
    setState(() => _data = data);
    showMessage(context, 'Saved. Pickups from now on use it.');
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(title: const Text('Donations')),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Row(children: [
                      _figure('${d['pieces']}', 'pieces donated'),
                      const SizedBox(width: 10),
                      _figure('${d['piecesMonth']}', 'this month'),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      _figure('${d['donors']}', d['donors'] == 1 ? 'customer gave' : 'customers gave'),
                      const SizedBox(width: 10),
                      _figure('${d['waiting']}', 'promised, not picked up yet'),
                    ]),
                    const SectionTitle('By laundry'),
                    if ((d['byLaundry'] as List).isEmpty)
                      const Text('No donations yet. Customers turn on "Donate old clothes" when they schedule a pickup.', style: TextStyle(color: muted)),
                    for (final l in d['byLaundry'])
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.local_laundry_service_outlined, color: Color(0xFF1A8F4C)),
                          title: Text(l['name'], style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('${l['orders']} ${l['orders'] == 1 ? 'pickup' : 'pickups'}'),
                          trailing: Text('${l['pieces']} pieces', style: const TextStyle(fontWeight: FontWeight.w800, color: ink)),
                        ),
                      ),
                    const SectionTitle('Coins'),
                    Form(
                      key: _form,
                      child: TextFormField(
                        controller: _coins,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Coins per donated piece',
                          helperText: 'Given when the laundry collects the clothes. Use 0 for none.',
                        ),
                        validator: (v) {
                          final n = int.tryParse(v!.trim());
                          return n != null && n >= 0 && n <= 1000 ? null : 'Enter a whole number from 0 to 1000';
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    BusyButton(label: 'Save', onPressed: _save),
                    const SectionTitle('Coming soon'),
                    const Text('Customers who tapped "Notify me":', style: TextStyle(color: muted)),
                    const SizedBox(height: 6),
                    for (final f in d['comingSoon'])
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.notifications_active_outlined, color: deepGold),
                          title: Text(f['name']),
                          trailing: Text('${f['asked']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ink)),
                        ),
                      ),
                  ]),
                ),
    );
  }

  Widget _figure(String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFEFF8F2), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFB7E2C6))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Color(0xFF155F36))),
            Text(label, style: const TextStyle(color: muted, fontSize: 12.5)),
          ]),
        ),
      );
}
