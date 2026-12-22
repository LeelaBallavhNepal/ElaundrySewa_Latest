import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';

/// For admins: friends who joined with a code, the customers who brought the most, and the coins each side gets.
class ReferralsAdminScreen extends StatefulWidget {
  const ReferralsAdminScreen({super.key});

  @override
  State<ReferralsAdminScreen> createState() => _ReferralsAdminScreenState();
}

class _ReferralsAdminScreenState extends State<ReferralsAdminScreen> {
  final _form = GlobalKey<FormState>();
  final _referrer = TextEditingController(), _friend = TextEditingController();
  Json? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _referrer.dispose();
    _friend.dispose();
    super.dispose();
  }

  void _show(Json data) {
    setState(() => _data = data);
    _referrer.text = '${data['referrerCoins']}';
    _friend.text = '${data['friendCoins']}';
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await api.get('admin/referrals');
      if (mounted) _show(data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final data = await api.post('admin/referrals', {'referrerCoins': int.parse(_referrer.text.trim()), 'friendCoins': int.parse(_friend.text.trim())});
    if (!mounted) return;
    _show(data);
    showMessage(context, 'Saved. Friends whose first order is delivered from now on get these.');
  }

  String? _coins(String? v) {
    final n = int.tryParse(v!.trim());
    return n != null && n >= 0 && n <= 10000 ? null : 'A whole number from 0 to 10000';
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(title: const Text('Referrals')),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Row(children: [
                      _figure('${d['joined']}', 'joined with a code'),
                      const SizedBox(width: 10),
                      _figure('${d['ordered']}', 'got their first order'),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [_figure('${d['coinsGiven']}', 'coins given for referrals')]),
                    const SectionTitle('Top inviters'),
                    if ((d['top'] as List).isEmpty) const Text('No friend has ordered with a code yet.', style: TextStyle(color: muted)),
                    for (final t in d['top'])
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.emoji_events_outlined, color: deepGold),
                          title: Text(t['name'], style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('${t['coins']} coins earned'),
                          trailing: Text('${t['friends']} ${t['friends'] == 1 ? 'friend' : 'friends'}', style: const TextStyle(fontWeight: FontWeight.w800, color: ink)),
                        ),
                      ),
                    const SectionTitle('Coins'),
                    Form(
                      key: _form,
                      child: Column(children: [
                        TextFormField(
                          controller: _referrer,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'For the customer who invites', helperText: "When the friend's first order is delivered. Use 0 for none."),
                          validator: _coins,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _friend,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'For the friend who joins', helperText: 'When their own first order is delivered. Use 0 for none.'),
                          validator: _coins,
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    BusyButton(label: 'Save', onPressed: _save),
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
