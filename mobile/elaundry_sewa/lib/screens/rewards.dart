import 'dart:async';
import 'dart:math';

import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ads.dart';
import '../api.dart';
import '../art.dart';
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
                    TealCard(
                      padding: const EdgeInsets.fromLTRB(20, 18, 12, 18),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Your coins balance', style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 14)),
                            const SizedBox(height: 4),
                            Text.rich(
                              TextSpan(children: [
                                TextSpan(text: '${w.balance}', style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w800, letterSpacing: -1)),
                                const TextSpan(text: '  coins', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                              ]),
                              style: const TextStyle(color: Colors.white),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Worth up to ${rupees(w.balance ~/ w.coinsPerRupee)} on orders',
                              style: const TextStyle(color: brandYellow, fontWeight: FontWeight.w600, fontSize: 13.5),
                            ),
                          ]),
                        ),
                        // A pile of coins.
                        const SizedBox(
                          width: 104,
                          height: 92,
                          child: Stack(children: [
                            Positioned(left: 0, bottom: 0, child: ArtImage(Art.coin, size: 58)),
                            Positioned(right: 0, bottom: 4, child: ArtImage(Art.coin, size: 54)),
                            Positioned(left: 26, top: 0, child: ArtImage(Art.coin, size: 62)),
                          ]),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    if (!w.on)
                      const Padding(padding: EdgeInsets.all(12), child: Text('Rewards are paused right now. Your coins are safe.', style: TextStyle(color: muted)))
                    else ...[
                      const SectionTitle('Earn more coins'),
                      MenuCard(children: [
                        MenuRow(
                          art: Art.die,
                          title: 'Spin the wheel',
                          subtitle: w.canSpin ? 'Win up to ${w.wheel.fold(0, (m, s) => s.coins > m ? s.coins : m)} coins daily' : 'Come back tomorrow for the next spin',
                          onTap: w.canSpin ? () => _open(SpinScreen(w.wheel)) : null,
                        ),
                        MenuRow(
                          art: Art.tv,
                          title: 'Watch an ad',
                          subtitle: w.adsLeft > 0 ? 'Earn ${w.coinsPerAd} coins per ad, ${w.adsLeft} left today' : 'No more ads today',
                          onTap: w.adsLeft > 0 ? () => _open(const AdScreen()) : null,
                        ),
                        if (w.coinsPer100Rupees > 0) MenuRow(art: Art.basket, title: 'Place an order', subtitle: 'Earn ${w.coinsPer100Rupees} coins on every ₹100, when delivered'),
                        if (w.coinsPerDonatedPiece > 0)
                          MenuRow(
                            art: Art.sari,
                            title: 'Donate old clothes',
                            subtitle: '${w.coinsPerDonatedPiece} coins a piece, with any pickup${w.donated > 0 ? ' · ${w.donated} donated so far' : ''}',
                          ),
                        if (w.referrerCoins > 0)
                          MenuRow(art: Art.gift, title: 'Invite friends', subtitle: 'Earn ${w.referrerCoins} coins for each friend, after their first order', onTap: () => _open(const ReferScreen())),
                      ]),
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
}

/// The wheel only shows the result: the server decides it. Coins, a deal to shop, or better luck next time.
class SpinScreen extends StatefulWidget {
  const SpinScreen(this.wheel, {super.key});
  final List<WheelSlice> wheel;

  @override
  State<SpinScreen> createState() => _SpinScreenState();
}

class _SpinScreenState extends State<SpinScreen> with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  double _turns = 0;
  bool _spinning = false;

  /// What came up: null before the spin.
  WheelSlice? _won;
  Offer? _deal;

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
      setState(() => _turns = SpinWheel.turnsTo(result['index'], widget.wheel.length));
      if (MediaQuery.disableAnimationsOf(context)) {
        _spin.value = 1;
      } else {
        await _spin.forward();
      }
      if (mounted) {
        setState(() {
          _won = WheelSlice(result['kind'] ?? 'coins', result['coins'] ?? 0);
          _deal = result['deal'] == null ? null : Offer.fromJson(result['deal']);
        });
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _spinning = false);
    }
  }

  String get _headline => switch (_won) {
        null => 'One free spin every day',
        WheelSlice(kind: 'coins', :final coins) => 'You won $coins coins!',
        WheelSlice(kind: 'deal') when _deal != null => 'You found a deal!',
        _ => 'Sorry, better luck next time!',
      };

  String get _detail => switch (_won) {
        null => 'Win coins or a shopping deal. Coins take money off your laundry.',
        WheelSlice(kind: 'coins') => 'They are in your wallet now.',
        WheelSlice(kind: 'deal') when _deal != null => 'A pick for you. Come back tomorrow for another spin.',
        _ => 'Come back tomorrow for another spin.',
      };

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: midnight,
        appBar: AppBar(
          title: const Text('Spin the wheel'),
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        body: DecoratedBox(
          // Navy, lit from the top in gold, as in the logo.
          decoration: const BoxDecoration(
            gradient: RadialGradient(center: Alignment(0, -1.1), radius: 1.3, colors: [Color(0xFF34507F), Color(0xFF0F4E55), midnight], stops: [0, .45, 1]),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Column(children: [
                  Semantics(
                    label: 'Prize wheel: ${widget.wheel.map((s) => s.kind == 'coins' ? '${s.coins} coins' : s.kind == 'deal' ? 'a deal' : 'no prize').join(', ')}',
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Stack(alignment: Alignment.topCenter, children: [
                          // A soft gold glow behind the wheel.
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: champagne.withValues(alpha: .35), blurRadius: 40, spreadRadius: 2)]),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: AnimatedBuilder(
                              animation: _spin,
                              builder: (_, child) => Transform.rotate(angle: Curves.easeOutQuart.transform(_spin.value) * _turns * 2 * pi, child: child),
                              child: CustomPaint(size: Size.infinite, painter: SpinWheel(widget.wheel)),
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down_rounded, size: 68, color: brandYellow, shadows: [Shadow(color: Color(0x80000000), blurRadius: 6)]),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  _GlassCard(
                    child: Column(children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(_headline, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                      const SizedBox(height: 6),
                      Text(_detail, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xCCFFFFFF))),
                      if (_deal case final deal?) ...[
                        const SizedBox(height: 14),
                        Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          child: ListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            leading: SizedBox(width: 48, child: PictureTile(name: deal.goesWith ?? deal.title)),
                            title: Text(deal.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: ink)),
                            subtitle: Text([?deal.text, if (deal.store != null) 'on ${deal.store}'].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
                            trailing: const Icon(Icons.open_in_new_rounded, color: midnight),
                            onTap: () => openOffer(context, deal),
                          ),
                        ),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: brandYellow,
                        foregroundColor: midnight,
                        disabledBackgroundColor: brandYellow.withValues(alpha: .5),
                        minimumSize: const Size.fromHeight(54),
                        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                      onPressed: _spinning ? null : _won == null ? _start : () => Navigator.pop(context),
                      child: Text(_won == null ? 'Spin' : 'Done'),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Frosted glass on navy: a faint white fill, a bright rim and a lighter top edge.
class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: .16), Colors.white.withValues(alpha: .05)]),
          border: Border.all(color: Colors.white.withValues(alpha: .22)),
        ),
        child: child,
      );
}

class SpinWheel extends CustomPainter {
  SpinWheel(this.wheel);
  final List<WheelSlice> wheel;

  /// Whole turns plus what brings the middle of a slice under the pointer at the top.
  static double turnsTo(int index, int count) => 6 - (index + .5) / count;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero), radius = size.shortestSide / 2, slice = 2 * pi / wheel.length;
    final box = Rect.fromCircle(center: centre, radius: radius);
    for (final (i, s) in wheel.indexed) {
      // Coins in navy and white by turn, deals in gold, misses in pale ivory: the logo's colours.
      final (fill, ink_) = switch (s.kind) {
        'deal' => (champagne, midnight),
        'none' => (const Color(0xFFE8ECF4), muted),
        _ => i % 4 == 0 ? (midnight, brandYellow) : (const Color(0xFF1A6B72), Colors.white),
      };
      final paint = Paint()
        ..shader = RadialGradient(colors: [Color.lerp(fill, Colors.white, .18)!, fill]).createShader(box);
      canvas.drawArc(box, -pi / 2 + i * slice, slice, true, paint);
      canvas.drawLine(centre, centre + Offset(cos(-pi / 2 + i * slice), sin(-pi / 2 + i * slice)) * radius, Paint()..color = const Color(0x55FFFFFF)..strokeWidth = 1.5);
      final text = TextPainter(
        text: TextSpan(text: s.label, style: TextStyle(fontSize: radius * (s.kind == 'coins' ? .15 : .1), fontWeight: FontWeight.w800, color: ink_, letterSpacing: .5)),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas
        ..save()
        ..translate(centre.dx, centre.dy)
        ..rotate((i + .5) * slice)
        ..translate(0, -radius * .7)
        ..rotate(pi / 2 * 0);
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      canvas.restore();
      text.dispose();
    }
    canvas
      ..drawCircle(centre, radius, Paint()..color = brandYellow..style = PaintingStyle.stroke..strokeWidth = 7)
      ..drawCircle(centre, radius - 4, Paint()..color = const Color(0x66FFFFFF)..style = PaintingStyle.stroke..strokeWidth = 1)
      ..drawCircle(centre, radius * .17, Paint()..shader = const LinearGradient(colors: [Color(0xFFF1DCA8), champagne]).createShader(Rect.fromCircle(center: centre, radius: radius * .17)))
      ..drawCircle(centre, radius * .17, Paint()..color = midnight..style = PaintingStyle.stroke..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(SpinWheel old) => old.wheel != wheel;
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
