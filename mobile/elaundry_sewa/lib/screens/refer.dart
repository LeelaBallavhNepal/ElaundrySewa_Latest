import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../api.dart';
import '../models.dart';
import '../photos.dart';
import '../state.dart';
import '../ui.dart';

/// The customer's own code to share, what inviting friends has earned them, and a place to enter a friend's code.
class Referral {
  Referral.fromJson(Json j)
    : code = j['code'],
      on = j['on'],
      referrerCoins = j['referrerCoins'],
      friendCoins = j['friendCoins'],
      joined = j['joined'],
      ordered = j['ordered'],
      earned = j['earned'],
      invitedBy = j['invitedBy'],
      canUseCode = j['canUseCode'];
  final String code;
  final bool on, canUseCode;
  final int referrerCoins, friendCoins, joined, ordered, earned;

  /// The first name of the friend whose code they joined with.
  final String? invitedBy;

  /// What goes out when they tap Share.
  String get message => on && friendCoins > 0
      ? 'I get my laundry picked up, cleaned and delivered with eLaundrySewa. '
            'Sign up with my code $code and get $friendCoins coins off your laundry after your first order.'
      : 'I get my laundry picked up, cleaned and delivered with eLaundrySewa. Sign up with my code $code.';
}

const _green = Color(0xFF1A8F4C);

class ReferScreen extends StatefulWidget {
  const ReferScreen({super.key});

  @override
  State<ReferScreen> createState() => _ReferScreenState();
}

class _ReferScreenState extends State<ReferScreen> {
  final _form = GlobalKey<FormState>();
  final _friendCode = TextEditingController();
  Referral? _r;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _friendCode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = Referral.fromJson(await api.get('referral'));
      if (mounted) setState(() => _r = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _copy(Referral r) async {
    await Clipboard.setData(ClipboardData(text: r.code));
    if (mounted) showMessage(context, 'Code copied');
  }

  Future<void> _useCode() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final r = Referral.fromJson(await api.post('referral/use', {'code': _friendCode.text.trim()}));
    if (!mounted) return;
    setState(() => _r = r);
    showMessage(
      context,
      r.on && r.friendCoins > 0 ? "Done! You get ${r.friendCoins} coins when your first order is delivered." : "Done! You joined with ${r.invitedBy}'s code.",
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      backgroundColor: pageGrey,
      appBar: AppBar(title: const Text('Refer a friend'), backgroundColor: pageGrey),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : r == null
          ? const PageLoader()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  _hero(r),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _figure(Icons.group_outlined, '${r.joined}', r.joined == 1 ? 'Friend joined' : 'Friends joined'),
                      const SizedBox(width: 10),
                      _figure(Icons.shopping_bag_outlined, '${r.ordered}', 'Ordered'),
                      const SizedBox(width: 10),
                      _figure(Icons.monetization_on_outlined, '${r.earned}', 'Coins earned'),
                    ],
                  ),
                  const SectionTitle('How it works'),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                    decoration: glassCard(radius: 18),
                    child: Column(
                      children: [
                        _step(1, 'Share your code with friends who are new to eLaundrySewa.'),
                        _step(2, 'They enter it when they sign up, or later in Refer a friend.'),
                        _step(
                          3,
                          r.on
                              ? 'When their first order is delivered, you get ${r.referrerCoins} coins'
                                    '${r.friendCoins > 0 ? ' and they get ${r.friendCoins}' : ''}.'
                              : 'Coins for invites are paused right now. Your code still links your friends to you.',
                        ),
                      ],
                    ),
                  ),
                  if (r.invitedBy != null) ...[
                    const SizedBox(height: 12),
                    _note(Icons.favorite_rounded, 'You joined with ${r.invitedBy}\'s code.'),
                  ] else if (r.canUseCode) ...[
                    const SectionTitle('Have a friend\'s code?'),
                    Form(
                      key: _form,
                      child: TextFormField(
                        controller: _friendCode,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          labelText: 'Friend\'s code',
                          helperText: r.on && r.friendCoins > 0 ? 'Get ${r.friendCoins} coins after your first order' : null,
                        ),
                        validator: (v) => v!.trim().isEmpty ? 'Enter the code your friend shared' : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    BusyButton(label: 'Use code', onPressed: _useCode),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _hero(Referral r) => TealCard(
    padding: const EdgeInsets.fromLTRB(20, 18, 16, 20),
    radius: 22,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.on ? 'Invite friends,\nearn ${r.referrerCoins} coins' : 'Invite your friends',
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1.2),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    r.on && r.friendCoins > 0 ? 'They get ${r.friendCoins} coins too, after their first order.' : 'Share eLaundrySewa with people you know.',
                    style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 13.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Photo(Photos.giftBox, size: 92),
          ],
        ),
        const SizedBox(height: 16),
        Semantics(
          label: 'Your code, ${r.code.split('').join(' ')}',
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: champagne.withValues(alpha: .7), width: 1.2),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'YOUR REFERRAL CODE',
                        style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1),
                      ),
                      Text(
                        r.code,
                        style: const TextStyle(color: brandYellow, fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: 4),
                      ),
                    ],
                  ),
                ),
                IconButton(tooltip: 'Copy code', color: Colors.white, icon: const Icon(Icons.copy_rounded), onPressed: () => _copy(r)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.share_rounded),
          label: const Text('Share with friends', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          onPressed: () => SharePlus.instance.share(ShareParams(text: r.message)),
        ),
      ],
    ),
  );

  Widget _figure(IconData icon, String value, String label) => Expanded(
    child: Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      decoration: glassCard(radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: deepGold, size: 22),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink),
          ),
          Text(label, style: const TextStyle(color: muted, fontSize: 12.5)),
        ],
      ),
    ),
  );

  Widget _step(int n, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: goldGradient),
          child: Text(
            '$n',
            style: const TextStyle(color: navy, fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(text, style: const TextStyle(color: ink, height: 1.35)),
          ),
        ),
      ],
    ),
  );

  Widget _note(IconData icon, String text) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: const Color(0xFFEFF8F2), borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        Icon(icon, color: _green),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Color(0xFF155F36), fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
