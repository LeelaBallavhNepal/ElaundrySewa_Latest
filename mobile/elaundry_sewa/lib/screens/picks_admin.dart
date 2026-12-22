import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../state.dart';
import '../ui.dart';

/// Turns Flipkart picks, outfit combos, deals, the game banner and ads on or off, and shows what is still to set up.
class PicksAdminScreen extends StatefulWidget {
  const PicksAdminScreen({super.key});

  @override
  State<PicksAdminScreen> createState() => _PicksAdminScreenState();
}

class _PicksAdminScreenState extends State<PicksAdminScreen> {
  Map<String, dynamic>? _s;
  String? _error;
  final _title = TextEditingController(), _text = TextEditingController(), _ios = TextEditingController(), _android = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_title, _text, _ios, _android]) {
      c.dispose();
    }
    super.dispose();
  }

  void _show(Map<String, dynamic> s) {
    _s = s;
    _title.text = s['gameTitle'] ?? '';
    _text.text = s['gameText'] ?? '';
    _ios.text = s['gameLink'] ?? '';
    _android.text = s['gameAndroidLink'] ?? '';
  }

  Future<void> _load() async {
    try {
      final s = await api.get('admin/picks') as Map<String, dynamic>;
      if (mounted) setState(() => _show(s));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    final s = _s!;
    final saved = await api.post('admin/picks', {
      for (final k in ['picksOn', 'combosOn', 'dealsOn', 'gameOn', 'appAdsOn', 'webAdsOn']) k: s[k],
      'gameTitle': _title.text,
      'gameText': _text.text,
      'gameLink': _ios.text,
      'gameAndroidLink': _android.text,
    });
    if (!mounted) return;
    setState(() => _show(saved as Map<String, dynamic>));
    showMessage(context, 'Saved.');
  }

  Widget _switch(String key, String title, String subtitle) => SwitchListTile(
        title: Text(title),
        subtitle: Text(subtitle),
        value: _s![key] as bool,
        onChanged: (v) => setState(() => _s![key] = v),
      );

  Widget _status(bool ok, String done, String todo) => ListTile(
        dense: true,
        leading: Icon(ok ? Icons.check_circle_rounded : Icons.info_outline_rounded, color: ok ? const Color(0xFF1A8F4C) : deepGold),
        title: Text(ok ? done : todo),
      );

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: const Text('Shopping picks and ads')),
      body: SafeArea(
        child: s == null
            ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  const SectionTitle('Set up on the server'),
                  _status(s['flipkartId'] == true, 'Flipkart affiliate id is set, so links earn commission.', 'No Flipkart affiliate id yet. Links open Flipkart but earn nothing.'),
                  _status(s['flipkartToken'] == true, 'Flipkart API token is set: live products and prices.', 'No Flipkart API token: customers see categories, not live products.'),
                  _status(s['adSense'] == true, 'AdSense is set up for the website.', 'AdSense is not set up, so the website shows no ads.'),
                  const SectionTitle('Customer home page'),
                  Card(
                    child: Column(children: [
                      _switch('picksOn', 'Complete the look', 'Products that go with the clothes they send for washing'),
                      _switch('combosOn', 'Outfit combos', 'Ready-made looks, like office wear or festive wear'),
                      _switch('dealsOn', 'New deals', 'Your own affiliate product links from Offers, then Flipkart deals'),
                      _switch('appAdsOn', 'Ads in the app', 'One Google ad on the home page. Never in the cart or at checkout'),
                      _switch('webAdsOn', 'Ads on the website', 'One Google ad on the website home page'),
                    ]),
                  ),
                  const SectionTitle('Game banner'),
                  Card(child: _switch('gameOn', 'Show the game banner', 'A banner for a game from friends of eLaundry Sewa')),
                  const SizedBox(height: 8),
                  TextField(controller: _title, maxLength: 80, decoration: const InputDecoration(labelText: 'Game name')),
                  TextField(controller: _text, maxLength: 200, decoration: const InputDecoration(labelText: 'One line about it')),
                  TextField(controller: _ios, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'App Store link', hintText: 'https://apps.apple.com/...')),
                  const SizedBox(height: 12),
                  TextField(controller: _android, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Play Store link (optional)', hintText: 'https://play.google.com/...')),
                  const SizedBox(height: 20),
                  BusyButton(label: 'Save', onPressed: _save),
                ],
              ),
      ),
    );
  }
}
