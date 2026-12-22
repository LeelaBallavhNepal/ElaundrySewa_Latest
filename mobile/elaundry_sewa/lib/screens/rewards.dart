import 'dart:async';
import 'dart:math';

import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ads.dart';
import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'friend_games.dart';
import 'refer.dart';

/// Opens a product, app or ad link outside the app and counts the tap.
Future<void> openOffer(BuildContext context, Offer offer) async {
  final link = Uri.tryParse(offer.link ?? '');
  if (link == null) return;
  api.post('offers/${offer.id}/opened').ignore();
  try {
    if (await launchUrl(link, mode: LaunchMode.externalApplication)) return;
  } on Exception {
    // The same message as when nothing can open it.
  }
  if (context.mounted) showMessage(context, "Couldn't open the link.");
}

/// Coins, how to earn them, and where they went.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Wallet? _wallet;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final wallet = await api.wallet();
      if (mounted) {
        setState(() {
          _wallet = wallet;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final w = _wallet;
    return Scaffold(
      appBar: AppBar(title: const Text('Coins and rewards')),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : w == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [brandTeal, brandBlue], begin: Alignment.topLeft, end: Alignment.bottomRight),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(children: [
                        const Icon(Icons.monetization_on_rounded, color: brandYellow, size: 52),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${w.balance} coins', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
                            Text('Worth ${rupees(w.balance ~/ w.coinsPerRupee)}. ${w.coinsPerRupee} ${w.coinsPerRupee == 1 ? 'coin' : 'coins'} = ₹1', style: const TextStyle(color: Colors.white)),
                          ]),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    if (!w.on)
                      const Padding(padding: EdgeInsets.all(12), child: Text('Rewards are paused right now. Your coins are safe.', style: TextStyle(color: muted)))
                    else ...[
                      const SectionTitle('Earn coins'),
                      _earn(Icons.casino_outlined, 'Spin the wheel', w.canSpin ? 'One free spin every day' : 'Come back tomorrow for the next spin', w.canSpin ? () => _open(SpinScreen(w.prizes)) : null),
                      _earn(Icons.smart_display_outlined, 'Watch an ad', w.adsLeft > 0 ? '+${w.coinsPerAd} coins each, ${w.adsLeft} left today' : 'No more ads today', w.adsLeft > 0 ? () => _open(const AdScreen()) : null),
                      if (w.coinsPer100Rupees > 0) _earn(Icons.local_laundry_service_outlined, 'Order laundry', '${w.coinsPer100Rupees} coins for every ₹100, when delivered', null),
                      if (w.coinsPerDonatedPiece > 0)
                        _earn(
                          Icons.volunteer_activism_outlined,
                          'Donate old clothes',
                          '${w.coinsPerDonatedPiece} coins a piece, with any pickup${w.donated > 0 ? ' · ${w.donated} donated so far' : ''}',
                          null,
                        ),
                      if (w.referrerCoins > 0)
                        _earn(Icons.group_add_outlined, 'Invite friends', '${w.referrerCoins} coins for each friend, after their first order', () => _open(const ReferScreen())),
                      const SectionTitle('Use coins'),
                      Text('Turn on "Use coins" when you schedule an order. Coins can pay for up to ${w.maxDiscountPercent}% of the cleaning price.', style: const TextStyle(color: muted)),
                    ],
                    const FriendsGamesList(),
                    const SectionTitle('History'),
                    if (w.entries.isEmpty) const Text('No coins yet.', style: TextStyle(color: muted)),
                    for (final e in w.entries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(e.label),
                        subtitle: Text(DateFormat('d MMM, h:mm a').format(e.at)),
                        trailing: Text('${e.coins > 0 ? '+' : ''}${e.coins}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: e.coins > 0 ? const Color(0xFF1B7F4B) : ink)),
                      ),
                  ]),
                ),
    );
  }

  Widget _earn(IconData icon, String title, String text, VoidCallback? onTap) => Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: CircleAvatar(backgroundColor: brandTeal.withValues(alpha: .12), child: Icon(icon, color: brandTeal)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(text),
          trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}

/// The wheel only shows the result: the server decides it.
class SpinScreen extends StatefulWidget {
  const SpinScreen(this.prizes, {super.key});
  final List<int> prizes;

  @override
  State<SpinScreen> createState() => _SpinScreenState();
}

class _SpinScreenState extends State<SpinScreen> with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  double _turns = 0;
  int? _won;
  bool _spinning = false;

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _spinning = true);
    try {
      final result = await api.post('wallet/spin');
      if (!mounted) return;
      setState(() => _turns = SpinWheel.turnsTo(result['index'], widget.prizes.length));
      if (MediaQuery.disableAnimationsOf(context)) {
        _spin.value = 1;
      } else {
        await _spin.forward();
      }
      if (mounted) setState(() => _won = result['coins']);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _spinning = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Spin the wheel')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                Semantics(
                  label: 'Prize wheel: ${widget.prizes.join(', ')} coins',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Stack(alignment: Alignment.topCenter, children: [
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: AnimatedBuilder(
                            animation: _spin,
                            builder: (_, child) => Transform.rotate(angle: Curves.easeOutQuart.transform(_spin.value) * _turns * 2 * pi, child: child),
                            child: CustomPaint(size: Size.infinite, painter: SpinWheel(widget.prizes)),
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down_rounded, size: 64, color: ink),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _won == null ? 'One free spin every day' : 'You won $_won coins!',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ink),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _spinning ? null : _won == null ? _start : () => Navigator.pop(context),
                    child: Text(_won == null ? 'Spin' : 'Done'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

class SpinWheel extends CustomPainter {
  SpinWheel(this.prizes);
  final List<int> prizes;

  static const _colours = [brandBlue, brandYellow, brandTeal, Colors.white];

  /// Whole turns plus what brings the middle of a slice under the pointer at the top.
  static double turnsTo(int index, int count) => 6 - (index + .5) / count;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero), radius = size.shortestSide / 2, slice = 2 * pi / prizes.length;
    final box = Rect.fromCircle(center: centre, radius: radius);
    for (final (i, prize) in prizes.indexed) {
      // With an odd number of slices the last would touch a first one of the same colour.
      final colour = i == prizes.length - 1 && i % 4 == 0 ? brandTeal : _colours[i % 4];
      canvas.drawArc(box, -pi / 2 + i * slice, slice, true, Paint()..color = colour);
      final text = TextPainter(
        text: TextSpan(text: '$prize', style: TextStyle(fontSize: radius * .17, fontWeight: FontWeight.w700, color: colour == brandBlue || colour == brandTeal ? Colors.white : ink)),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas
        ..save()
        ..translate(centre.dx, centre.dy)
        ..rotate((i + .5) * slice)
        ..translate(0, -radius * .72);
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      canvas.restore();
      text.dispose();
    }
    canvas
      ..drawCircle(centre, radius, Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = 6)
      ..drawCircle(centre, radius * .16, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(SpinWheel old) => old.prizes != prizes;
}

/// Shows one ad from the server. The coins come only after the full time.
class AdScreen extends StatefulWidget {
  const AdScreen({super.key});

  @override
  State<AdScreen> createState() => _AdScreenState();
}

class _AdScreenState extends State<AdScreen> {
  Offer? _ad;
  String? _ticket, _error;
  int _left = 0, _coins = 0;
  bool _done = false;
  Timer? _timer;

  /// From AdMob, when set up: true once watched to the end, false if closed early, null if none was shown.
  bool? _watched;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await api.post('wallet/ad');
      if (!mounted) return;
      setState(() {
        _ad = data['ad'] == null ? null : Offer.fromJson(data['ad']);
        _ticket = data['ticket'];
        _coins = data['coins'];
        _left = data['seconds'];
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => _left--);
        if (_left <= 0) t.cancel();
      });
      await _watch();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Plays an AdMob ad when the app is built with one; otherwise the admin's ad below is the ad.
  Future<void> _watch() async {
    if (rewardedUnit == null) return;
    final watched = await showRewardedAd();
    if (mounted) setState(() => _watched = watched);
  }

  Future<void> _claim() async {
    await api.post('wallet/ad/$_ticket');
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    return Scaffold(
      appBar: AppBar(title: const Text('Advertisement')),
      body: SafeArea(
        child: _error != null
            ? EmptyNote(icon: Icons.smart_display_outlined, title: _error!, action: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Back')))
            : _ticket == null
                ? const Center(child: CircularProgressIndicator())
                : Column(children: [
                    Expanded(
                      child: ListView(padding: const EdgeInsets.all(16), children: [
                        if (ad == null)
                          const EmptyNote(icon: Icons.smart_display_rounded, title: 'Thanks for watching', detail: 'Your coins are worth money off your next laundry order.')
                        else ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: AspectRatio(aspectRatio: 4 / 3, child: OfferPicture(ad, icon: Icons.campaign_outlined, fit: BoxFit.contain)),
                        ),
                        const SizedBox(height: 16),
                        Text(ad.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ink)),
                        if (ad.text != null) ...[const SizedBox(height: 6), Text(ad.text!, style: const TextStyle(fontSize: 16, color: ink))],
                        if (ad.link != null)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(onPressed: () => openOffer(context, ad), icon: const Icon(Icons.open_in_new_rounded), label: Text('Visit ${ad.store}')),
                          ),
                        ],
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: _done
                          ? Column(children: [
                              Text('You got $_coins coins!', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink)),
                              const SizedBox(height: 12),
                              SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))),
                            ])
                          : _watched == false
                              ? BusyButton(label: 'Watch to the end for $_coins coins', icon: Icons.replay_rounded, onPressed: _watch)
                              : BusyButton(label: _left > 0 ? 'Your coins in $_left s' : 'Get $_coins coins', onPressed: _left > 0 ? null : _claim),
                    ),
                  ]),
      ),
    );
  }
}
