import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../app_config.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';

/// For admins: the support contact customers and laundries see, the AdMob ad units the app shows, and whether customers
/// can scan a photo of their clothes.
class AppSettingsAdminScreen extends StatefulWidget {
  const AppSettingsAdminScreen({super.key});

  @override
  State<AppSettingsAdminScreen> createState() => _AppSettingsAdminScreenState();
}

class _AppSettingsAdminScreenState extends State<AppSettingsAdminScreen> {
  static const _keys = ['supportEmail', 'supportPhone', 'adRewardedAndroid', 'adBannerAndroid', 'adRewardedIos', 'adBannerIos'];
  static final _adUnit = RegExp(r'^(test|ca-app-pub-[0-9]{10,20}/[0-9]{6,12})$');
  final _form = GlobalKey<FormState>();
  late final _fields = {for (final k in _keys) k: TextEditingController()};
  bool _loaded = false, _photoScan = false;

  /// "demo" when the server answers scans with sample items instead of reading the photo.
  String? _scanner;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _show(Json data) {
    for (final k in _keys) {
      _fields[k]!.text = data[k] ?? '';
    }
    setState(() {
      _photoScan = data['photoScan'] ?? false;
      _scanner = data['scanner'];
      _loaded = true;
    });
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await api.get('admin/app-settings');
      if (mounted) _show(data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final data = await api.post('admin/app-settings', {for (final k in _keys) k: _fields[k]!.text.trim(), 'photoScan': _photoScan});
    if (!mounted) return;
    _show(data);
    await appConfig.load();
    if (mounted) showMessage(context, 'Saved. Phones pick it up the next time the app opens.');
  }

  String? _email(String? v) => v!.trim().isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : 'Enter a valid email';
  String? _phone(String? v) => v!.trim().isEmpty || RegExp(r'^\+?[0-9 ]{6,18}$').hasMatch(v.trim()) ? null : 'Enter a valid phone number';
  String? _ad(String? v) => v!.trim().isEmpty || _adUnit.hasMatch(v.trim()) ? null : 'Looks like ca-app-pub-1234567890123456/1234567890, or type test';

  Widget _field(String key, String label, {String? helper, String? Function(String?)? validator, TextInputType? type}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: _fields[key],
      keyboardType: type,
      autocorrect: false,
      decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 3),
      validator: validator,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('App settings')),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : !_loaded
          ? const PageLoader()
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const SectionTitle('Adding clothes'),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                      title: const Text('Scan clothes from a photo'),
                      subtitle: Text(
                        _photoScan
                            ? 'On: customers can take a photo and the clothes are found for them, or pick from the price list.'
                            : 'Off: customers pick their clothes from the price list and add a photo of them.',
                      ),
                      value: _photoScan,
                      onChanged: (v) => setState(() => _photoScan = v),
                    ),
                  ),
                  const Text(
                    'Each scan is a paid Claude request, a few paise with Claude Haiku. Laundries reading their price list from a photo '
                    'are not affected by this switch.',
                    style: TextStyle(color: muted),
                  ),
                  if (_scanner == 'demo') ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: const Color(0x1AE3AE45), borderRadius: BorderRadius.circular(14)),
                      child: const Text(
                        'This server is in demo mode: scans show sample items, not what is in the photo. '
                        'Add the Anthropic API key on the server and set ClothesDetection:Provider to Claude first.',
                        style: TextStyle(color: ink, height: 1.35),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  const SectionTitle('Support'),
                  const Text(
                    'Customers and laundries see Support in Account and on their reports. The email opens first; '
                    'with no email, the phone number is dialled. Leave both empty to hide it.',
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 14),
                  _field('supportEmail', 'Support email', validator: _email, type: TextInputType.emailAddress),
                  _field('supportPhone', 'Support phone', validator: _phone, type: TextInputType.phone),
                  const SizedBox(height: 8),
                  const SectionTitle('AdMob ad units'),
                  const Text(
                    'From your AdMob account, under Apps, Ad units. Type test to show Google\'s test ads, which never pay. '
                    'Leave a box empty to show no AdMob ad there.',
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 14),
                  _field('adRewardedAndroid', 'Watch and earn, Android', helper: 'A rewarded ad unit', validator: _ad),
                  _field('adBannerAndroid', 'Home banner, Android', helper: 'An adaptive banner ad unit', validator: _ad),
                  _field('adRewardedIos', 'Watch and earn, iPhone', validator: _ad),
                  _field('adBannerIos', 'Home banner, iPhone', validator: _ad),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: const Color(0x1AE3AE45), borderRadius: BorderRadius.circular(14)),
                    child: const Text(
                      'Real ads also need your AdMob app ID inside the app. It is set when the app is built, not here: '
                      'send it to whoever builds the app.',
                      style: TextStyle(color: ink, height: 1.35),
                    ),
                  ),
                  const SizedBox(height: 20),
                  BusyButton(label: 'Save', onPressed: _save),
                ],
              ),
            ),
    );
  }
}

/// For admins: how many customers and laundries chose each answer to "How did you hear about us?" at sign-up.
class HeardFromScreen extends StatelessWidget {
  const HeardFromScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('How people found us')),
      body: LoadedList<Json>(
        load: () async => [for (final g in await api.get('admin/heard-from') as List) g as Json],
        empty: const EmptyNote(icon: Icons.campaign_outlined, title: 'No sign-ups yet'),
        itemBuilder: (context, g, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [SectionTitle(g['who'] == 'laundries' ? 'Laundries' : 'Customers'), _Table(g), const SizedBox(height: 12)],
        ),
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table(this.group);
  final Json group;

  @override
  Widget build(BuildContext context) {
    final sources = [for (final s in group['sources']) s as Json]..sort((a, b) => (b['total'] as int).compareTo(a['total'] as int));
    final top = sources.fold<int>(0, (m, s) => s['total'] > m ? s['total'] : m);
    Widget row(String label, String last30, String total, {bool head = false, double? share}) {
      final style = TextStyle(fontWeight: head ? FontWeight.w800 : FontWeight.w600, color: head ? muted : ink, fontSize: head ? 12 : 14);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: style)),
                SizedBox(
                  width: 70,
                  child: Text(last30, style: style, textAlign: TextAlign.end),
                ),
                SizedBox(
                  width: 60,
                  child: Text(total, style: style, textAlign: TextAlign.end),
                ),
              ],
            ),
            if (share != null) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: share, minHeight: 5, backgroundColor: const Color(0x14000000), color: champagne),
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      decoration: glassCard(radius: 16),
      child: Column(
        children: [
          row('ANSWER', 'LAST 30 DAYS', 'ALL', head: true),
          for (final s in sources) row(s['label'], '${s['last30']}', '${s['total']}', share: top == 0 ? 0 : s['total'] / top),
          if (group['notAsked'] > 0) row('Not asked (joined earlier or at a counter)', '', '${group['notAsked']}'),
        ],
      ),
    );
  }
}
