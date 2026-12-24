import 'dart:async';
import 'dart:math';

import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ads.dart';
import '../api.dart';
import '../models.dart';
import '../photos.dart';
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
      backgroundColor: pageGrey,
      appBar: AppBar(title: const Text('Coins & rewards'), backgroundColor: pageGrey),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : w == null
          ? const PageLoader()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                children: [
                  CoinBalanceCard(w),
                  const SizedBox(height: 4),
                  if (!w.on)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Rewards are paused right now. Your coins are safe.', style: TextStyle(color: muted)),
                    )
                  else ...[
                    const SectionTitle('Earn more coins'),
                    MenuCard(
                      children: [
                        MenuRow(
                          photo: Photos.wheel,
                          title: 'Spin the wheel',
                          subtitle: w.canSpin
                              ? 'Spin daily and win up to ${w.wheel.fold(0, (m, s) => s.coins > m ? s.coins : m)} coins'
                              : 'Come back tomorrow for the next spin',
                          onTap: w.canSpin ? () => _open(SpinScreen(w.wheel)) : null,
                        ),
                        MenuRow(
                          photo: Photos.play,
                          title: 'Watch an ad',
                          subtitle: w.adsLeft > 0 ? 'Watch a short video and get ${w.coinsPerAd} coins, ${w.adsLeft} left today' : 'No more ads today',
                          onTap: w.adsLeft > 0 ? () => _open(const AdScreen()) : null,
                        ),
                        if (w.coinsPer100Rupees > 0)
                          MenuRow(photo: Photos.bag, title: 'Place an order', subtitle: 'Get ${w.coinsPer100Rupees} coins on every ₹100, when delivered'),
                        if (w.coinsPerDonatedPiece > 0)
                          MenuRow(
                            photo: Photos.donationBox,
                            title: 'Donate old clothes',
                            subtitle: '${w.coinsPerDonatedPiece} coins a piece, with any pickup${w.donated > 0 ? ' · ${w.donated} donated so far' : ''}',
                          ),
                        if (w.referrerCoins > 0)
                          MenuRow(
                            photo: Photos.friends,
                            title: 'Invite friends',
                            subtitle: 'Invite a friend and earn ${w.referrerCoins} coins when they place their first order',
                            onTap: () => _open(const ReferScreen()),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  MenuCard(
                    children: [
                      MenuRow(
                        photo: Photos.coins,
                        title: 'Redeem your coins',
                        subtitle:
                            '${w.coinsPerRupee} coins = ₹1 (e.g. ${w.balance > 0 ? w.balance : 100} coins = ${coinValue(w.balance > 0 ? w.balance : 100, w.coinsPerRupee)}). '
                            'Turn on "Use coins" at checkout, for up to ${w.maxDiscountPercent}% of the cleaning price.',
                      ),
                      MenuRow(icon: Icons.history_rounded, title: 'Reward history', onTap: () => _open(CoinHistoryScreen(w))),
                    ],
                  ),
                  const FriendsGamesList(),
                ],
              ),
            ),
    );
  }
}

/// Coins in rupees, to the paisa: 251 coins at 10 a rupee are ₹25.10.
String coinValue(int coins, int perRupee) => '₹${(coins / perRupee).toStringAsFixed(2)}';

/// The balance on the brand's teal, with what it is worth and the rate, and a stack of gold coins.
class CoinBalanceCard extends StatelessWidget {
  const CoinBalanceCard(this.w, {super.key});
  final Wallet w;

  @override
  Widget build(BuildContext context) => TealCard(
    padding: const EdgeInsets.fromLTRB(20, 18, 8, 18),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Your coins balance', style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 15)),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${w.balance}',
                      style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1),
                    ),
                    const TextSpan(
                      text: ' coins',
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.6),
                    ),
                  ],
                ),
                style: const TextStyle(color: brandYellow),
              ),
              const SizedBox(height: 2),
              Text(
                'Worth ${coinValue(w.balance, w.coinsPerRupee)}  (${w.coinsPerRupee} coins = ₹1)',
                style: const TextStyle(color: Color(0xE6FFFFFF), fontWeight: FontWeight.w600, fontSize: 13.5),
              ),
            ],
          ),
        ),
        const Photo(Photos.coins, size: 108),
      ],
    ),
  );
}

/// Every coin in and out: totals earned and redeemed, then each change, newest first.
class CoinHistoryScreen extends StatelessWidget {
  const CoinHistoryScreen(this.w, {super.key});
  final Wallet w;

  static (IconData, Color) _look(CoinEntry e) => switch (e.kind) {
    'OrderReward' => (Icons.star_rounded, const Color(0xFFD29C3E)),
    'Referral' || 'Joined' => (Icons.card_giftcard_rounded, const Color(0xFFE0526B)),
    'Spent' || 'Converted' => (Icons.autorenew_rounded, const Color(0xFFE07A2E)),
    'Spin' => (Icons.casino_outlined, const Color(0xFF8B5CF6)),
    'Ad' => (Icons.play_circle_outline_rounded, const Color(0xFF0891B2)),
    'Donation' => (Icons.volunteer_activism_outlined, const Color(0xFF16A34A)),
    _ => (Icons.undo_rounded, muted),
  };

  @override
  Widget build(BuildContext context) {
    final earned = w.entries.where((e) => e.coins > 0).fold(0, (n, e) => n + e.coins);
    final redeemed = w.entries.where((e) => e.coins < 0).fold(0, (n, e) => n - e.coins);
    Widget total(String label, String value, IconData icon, Color colour) => Expanded(
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: colour.withValues(alpha: .12), shape: BoxShape.circle),
            child: Icon(icon, color: colour, size: 22),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                Text(
                  value,
                  style: TextStyle(color: colour, fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: pageGrey,
      appBar: AppBar(title: const Text('Coins & rewards history'), backgroundColor: pageGrey),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          CoinBalanceCard(w),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: glassCard(radius: 18),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  total('Earned', '+$earned coins', Icons.arrow_upward_rounded, const Color(0xFF16A34A)),
                  const VerticalDivider(width: 20, color: hairline),
                  total('Redeemed', '-$redeemed coins', Icons.arrow_downward_rounded, const Color(0xFFDC2626)),
                ],
              ),
            ),
          ),
          const SectionTitle('Transaction history'),
          if (w.entries.isEmpty)
            const EmptyNote(icon: Icons.monetization_on_outlined, title: 'No coins yet', detail: 'Spin the wheel, watch an ad or place an order to earn some.')
          else
            MenuCard(
              children: [
                for (final e in w.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(color: _look(e).$2.withValues(alpha: .12), shape: BoxShape.circle),
                          child: Icon(_look(e).$1, color: _look(e).$2, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.label,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: ink),
                              ),
                              Text(DateFormat('d MMM, h:mm a').format(e.at), style: const TextStyle(color: muted, fontSize: 12.5)),
                            ],
                          ),
                        ),
                        Text(
                          '${e.coins > 0 ? '+' : ''}${e.coins}',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: e.coins > 0 ? const Color(0xFF16A34A) : const Color(0xFFDC2626)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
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
      titleTextStyle: const TextStyle(fontFamily: brandFont, color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -.3),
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
            child: Column(
              children: [
                Semantics(
                  label:
                      'Prize wheel: ${widget.wheel.map((s) => s.kind == 'coins'
                          ? '${s.coins} coins'
                          : s.kind == 'deal'
                          ? 'a deal'
                          : 'no prize').join(', ')}',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final side = box.maxWidth;
                          return Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Padding(
                                padding: EdgeInsets.all(side * .04),
                                // A soft gold glow from under the rim; the wheel covers the rest of it.
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [BoxShadow(color: champagne.withValues(alpha: .45), blurRadius: 40)],
                                  ),
                                  child: AnimatedBuilder(
                                    animation: _spin,
                                    builder: (_, child) => Transform.rotate(angle: Curves.easeOutQuart.transform(_spin.value) * _turns * 2 * pi, child: child),
                                    child: CustomPaint(size: Size.infinite, painter: SpinWheel(widget.wheel)),
                                  ),
                                ),
                              ),
                              // The hub stays still while the wheel turns under it: gold, with the logo.
                              Container(
                                width: side * .23,
                                height: side * .23,
                                padding: EdgeInsets.all(side * .035),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const RadialGradient(
                                    center: Alignment(-.35, -.4),
                                    colors: [Color(0xFFFFF1CC), Color(0xFFE9C273), Color(0xFFB5862F)],
                                    stops: [0, .55, 1],
                                  ),
                                  border: Border.all(color: navy, width: 3),
                                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 3))],
                                ),
                                child: const FittedBox(child: BrandMark(size: 60)),
                              ),
                              Positioned(
                                top: 0,
                                child: CustomPaint(size: Size(side * .12, side * .14), painter: const WheelPointer()),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                _GlassCard(
                  child: Column(
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _headline,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _detail,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xCCFFFFFF)),
                      ),
                      if (_deal case final deal?) ...[
                        const SizedBox(height: 14),
                        Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          child: ListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            leading: SizedBox(width: 48, child: PictureTile(name: deal.goesWith ?? deal.title)),
                            title: Text(
                              deal.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
                            ),
                            subtitle: Text([?deal.text, if (deal.store != null) 'on ${deal.store}'].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
                            trailing: const Icon(Icons.open_in_new_rounded, color: midnight),
                            onTap: () => openOffer(context, deal),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                GoldButton(
                  label: _spinning
                      ? 'Spinning…'
                      : _won == null
                      ? 'Spin'
                      : 'Done',
                  onPressed: _spinning
                      ? null
                      : _won == null
                      ? _start
                      : () => Navigator.pop(context),
                ),
              ],
            ),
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
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white.withValues(alpha: .16), Colors.white.withValues(alpha: .05)],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: .22)),
    ),
    child: child,
  );
}

/// The prize wheel in the logo's colours: navy and teal coin slices, gold deals, ivory misses, inside a polished gold
/// rim set with lights.
class SpinWheel extends CustomPainter {
  SpinWheel(this.wheel);
  final List<WheelSlice> wheel;

  /// Whole turns plus what brings the middle of a slice under the pointer at the top.
  static double turnsTo(int index, int count) => 6 - (index + .5) / count;

  static const _rimGold = [Color(0xFFB5862F), Color(0xFFF7E3A8), Color(0xFFC99A45), Color(0xFFFFF1CC), Color(0xFFB98A35), Color(0xFFF2D795), Color(0xFFB5862F)];

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero), outer = size.shortestSide / 2, slice = 2 * pi / wheel.length;
    final radius = outer * .87, hub = outer * .25;
    final box = Rect.fromCircle(center: centre, radius: radius);

    // The rim: a gold band that catches the light as it turns.
    canvas
      ..drawCircle(centre, outer, Paint()..shader = const SweepGradient(colors: _rimGold).createShader(Rect.fromCircle(center: centre, radius: outer)))
      ..drawCircle(
        centre,
        outer - 1,
        Paint()
          ..color = const Color(0x807A5A1E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );

    var coinSlices = 0;
    for (final (i, s) in wheel.indexed) {
      final start = -pi / 2 + i * slice;
      final (fill, text, small) = switch (s.kind) {
        'deal' => (const Color(0xFFE3B65C), navy, navy),
        'none' => (const Color(0xFFF8F1E2), const Color(0xFF9A7B45), const Color(0xFF9A7B45)),
        _ => coinSlices++ % 2 == 0 ? (navy, brandYellow, const Color(0xCCF2C66B)) : (deepTeal, Colors.white, const Color(0xCCFFFFFF)),
      };
      canvas.drawArc(
        box,
        start,
        slice,
        true,
        Paint()
          ..shader = RadialGradient(
            colors: [Color.lerp(fill, Colors.black, .12)!, fill, Color.lerp(fill, Colors.white, .1)!],
            stops: const [.2, .7, 1],
          ).createShader(box),
      );

      // Its prize, read from the rim inwards: the number of coins with "coins" under it, or DEAL or OOPS.
      canvas
        ..save()
        ..translate(centre.dx, centre.dy)
        ..rotate((i + .5) * slice);
      if (s.kind == 'coins') {
        _label(canvas, s.label, Offset(0, -radius * .7), TextStyle(fontSize: radius * .17, fontWeight: FontWeight.w800, color: text, height: 1));
        _label(canvas, 'COINS', Offset(0, -radius * .53), TextStyle(fontSize: radius * .065, fontWeight: FontWeight.w800, color: small, letterSpacing: 1.5));
      } else {
        _label(canvas, s.label, Offset(0, -radius * .66), TextStyle(fontSize: radius * .1, fontWeight: FontWeight.w800, color: text, letterSpacing: 1));
      }
      canvas.restore();
    }

    // Gold lines between the slices, from the hub to the rim.
    final line = Paint()
      ..color = const Color(0xCCE3C58A)
      ..strokeWidth = 2;
    for (var i = 0; i < wheel.length; i++) {
      final direction = Offset(cos(-pi / 2 + i * slice), sin(-pi / 2 + i * slice));
      canvas.drawLine(centre + direction * hub, centre + direction * radius, line);
    }

    canvas
      // A dark edge where the slices meet the rim, and a shadow ring under the hub.
      ..drawCircle(
        centre,
        radius,
        Paint()
          ..color = navy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      )
      ..drawCircle(
        centre,
        hub + 4,
        Paint()
          ..color = const Color(0x55000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );

    // Lights around the rim, every other one brighter.
    final lights = max(16, wheel.length * 2), ring = (outer + radius) / 2, bulb = (outer - radius) * .26;
    for (var i = 0; i < lights; i++) {
      final at = centre + Offset(cos(2 * pi * i / lights), sin(2 * pi * i / lights)) * ring;
      final bright = i.isEven;
      canvas
        ..drawCircle(
          at,
          bulb * 1.9,
          Paint()
            ..color = (bright ? const Color(0xFFFFF4D6) : const Color(0xFFFFE3A0)).withValues(alpha: bright ? .55 : .3)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, bulb),
        )
        ..drawCircle(at, bulb, Paint()..color = bright ? const Color(0xFFFFFBEF) : const Color(0xFFF6DFA4));
    }
  }

  static void _label(Canvas canvas, String text, Offset at, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(fontFamily: brandFont),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at - Offset(painter.width / 2, painter.height / 2));
    painter.dispose();
  }

  @override
  bool shouldRepaint(SpinWheel old) => old.wheel != wheel;
}

/// The gold pointer over the top of the wheel.
class WheelPointer extends CustomPainter {
  const WheelPointer();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w / 2, h)
      ..lineTo(w * .08, h * .5)
      ..arcToPoint(Offset(w * .92, h * .5), radius: Radius.circular(w * .44), largeArc: true)
      ..close();
    canvas
      ..drawShadow(path, Colors.black, 4, false)
      ..drawPath(
        path,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF1CC), Color(0xFFE9C273), Color(0xFFB5862F)],
          ).createShader(Offset.zero & size),
      )
      ..drawPath(
        path,
        Paint()
          ..color = navy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      )
      ..drawCircle(Offset(w / 2, h * .36), w * .13, Paint()..color = navy);
  }

  @override
  bool shouldRepaint(WheelPointer old) => false;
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
            ? EmptyNote(
                icon: Icons.smart_display_outlined,
                title: _error!,
                action: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
              )
            : _ticket == null
            ? const PageLoader()
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (ad == null)
                          const EmptyNote(
                            icon: Icons.smart_display_rounded,
                            title: 'Thanks for watching',
                            detail: 'Your coins are worth money off your next laundry order.',
                          )
                        else ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: AspectRatio(
                              aspectRatio: 4 / 3,
                              child: OfferPicture(ad, icon: Icons.campaign_outlined, fit: BoxFit.contain),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            ad.title,
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ink),
                          ),
                          if (ad.text != null) ...[const SizedBox(height: 6), Text(ad.text!, style: const TextStyle(fontSize: 16, color: ink))],
                          if (ad.link != null)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () => openOffer(context, ad),
                                icon: const Icon(Icons.open_in_new_rounded),
                                label: Text('Visit ${ad.store}'),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: _done
                        ? Column(
                            children: [
                              Text(
                                'You got $_coins coins!',
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
                              ),
                            ],
                          )
                        : _watched == false
                        ? BusyButton(label: 'Watch to the end for $_coins coins', icon: Icons.replay_rounded, onPressed: _watch)
                        : BusyButton(label: _left > 0 ? 'Your coins in $_left s' : 'Get $_coins coins', onPressed: _left > 0 ? null : _claim),
                  ),
                ],
              ),
      ),
    );
  }
}
