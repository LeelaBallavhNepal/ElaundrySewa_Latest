import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show MethodChannel, SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import 'ui.dart';

/// The splash's navy, the same as Android's own splash (android/app/src/main/res/values/colors.xml), so the two meet without a jump.
const splashNavy = navy;

/// The mark's ivory and the gold of its wave, left to right, as in the app icon Android draws on its splash.
const _markIvory = Color(0xFFF8F4EC);
const _markGold = (Color(0xFFE3C689), Color(0xFFBA9147));

/// Android's splash shows one picture (android/app/src/main/res/drawable-nodpi/splash_icon.png): the mark with the
/// name under it, both inside the circle Android cuts its splash icon to, a third of the picture's side from its
/// middle. Where they sit in the picture, as parts of its side: the mark's width and the height of its middle, the
/// name's width and the height of its middle. The picture is drawn from these, with BrandMarkPainter and the wordmark.
const splashIconMarkWidth = 136 / 432, splashIconMarkMiddle = 191.4 / 432;
const splashIconNameWidth = 215 / 432, splashIconNameMiddle = 293 / 432;

/// How wide Android draws that picture, in the middle of the screen, when it doesn't say: before Android 12, as
/// launch_background.xml has it.
const _nativeIconSide = 288.0;

/// How far down that picture its light part starts (the mark's top; the mark is as tall as it is wide).
const _pictureLightTop = splashIconMarkMiddle - splashIconMarkWidth / 2;

/// The wordmark picture's height for its width.
const _wordmarkShape = 252 / 1732;

/// The box around the light parts of what Android 12 and later drew on their splash, in this app's logical pixels.
/// Most phones draw the splash picture (the mark with the name, wider than it is tall), at their own size; some
/// (OnePlus, Oppo, Realme) draw the app icon, so just the mark. MainActivity says just before it fades Android's
/// splash out, so the loader underneath can start from exactly what was there.
final nativeSplashDrawn = ValueNotifier<Rect?>(null);

/// Listens for MainActivity's word of what Android's splash showed.
void listenForNativeSplash() {
  const MethodChannel('elaundry/splash').setMethodCallHandler((call) async {
    if (call.method != 'drawn') return;
    final at = (call.arguments as Map).cast<String, num>();
    nativeSplashDrawn.value = Rect.fromLTWH(at['left']!.toDouble(), at['top']!.toDouble(), at['width']!.toDouble(), at['height']!.toDouble());
  });
}

/// How wide the drawn mark is inside BrandMarkPainter's square, and how far its middle sits from the square's middle.
const _markShare = .81, _markShiftX = 0.0, _markShiftY = .015;

/// The full-screen loader while the app starts.
///
/// With [intro] it carries on from Android's splash: the mark and the name start where Android left them, then the
/// mark rises into a glass ring that turns while the app loads, the name rises under it, and the line about the
/// service and a progress bar come in.
/// Without it (when the app loads again, such as after "Try again") everything is in place from the start.
class BrandLoader extends StatefulWidget {
  const BrandLoader({super.key, this.intro = false});
  final bool intro;

  @override
  State<BrandLoader> createState() => _BrandLoaderState();
}

class _BrandLoaderState extends State<BrandLoader> with TickerProviderStateMixin {
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300), value: widget.intro ? 0 : 1);
  late final _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));

  @override
  void initState() {
    super.initState();
    nativeSplashDrawn.addListener(_nativeSplashLeaving);
  }

  bool _replayed = false;

  /// Android's splash lies over this until it says what it showed, then fades. Nobody saw the intro under it (and the
  /// first frames can take a second, which the intro counts), so it plays again from the start, under the fading splash.
  void _nativeSplashLeaving() {
    if (!widget.intro || _replayed || !_loop.isAnimating) return;
    _replayed = true;
    _intro.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // People who turn animations off get the finished screen, still.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _intro.value = 1;
      _loop.stop();
    } else {
      if (_intro.value < 1 && !_intro.isAnimating) _intro.forward();
      if (!_loop.isAnimating) _loop.repeat();
    }
  }

  @override
  void dispose() {
    nativeSplashDrawn.removeListener(_nativeSplashLeaving);
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  /// The part of the intro from [from] to [to] (fractions of it), eased.
  double _part(double from, double to, [Curve curve = Curves.easeOutCubic]) => curve.transform(((_intro.value - from) / (to - from)).clamp(0, 1));

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: DefaultTextStyle(
      style: const TextStyle(fontFamily: brandFont, color: ivory, fontSize: 15, decoration: TextDecoration.none),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final padding = MediaQuery.paddingOf(context);
          const halo = 176.0;
          final haloCentre = Offset(size.width / 2, size.height * .42);
          return AnimatedBuilder(
            animation: Listenable.merge([_intro, _loop, nativeSplashDrawn]),
            builder: (context, _) {
              final rise = _part(.05, .55, Curves.easeInOutCubic);
              final nameRise = _part(.12, .62, Curves.easeInOutCubic);
              final glass = _part(.25, .6);
              final line = _part(.5, .85);
              final footer = _part(.65, 1);
              // What Android's splash showed: its picture with the name (wider than tall) where it says so, else in
              // the middle at the size older Androids draw it; or just the mark, where phones draw the app icon.
              final drawn = nativeSplashDrawn.value;
              final withName = drawn == null || drawn.width > drawn.height * 1.08;
              final side = drawn == null ? _nativeIconSide : drawn.width / (withName ? splashIconNameWidth : splashIconMarkWidth);
              final picture = drawn == null
                  ? Rect.fromCenter(center: size.center(Offset.zero), width: side, height: side)
                  : Rect.fromLTWH(
                      drawn.center.dx - side / 2,
                      withName ? drawn.top - side * _pictureLightTop : drawn.center.dy - side * splashIconMarkMiddle,
                      side,
                      side,
                    );
              Offset inPicture(double down) => Offset(picture.center.dx, picture.top + picture.height * down);
              // The mark: where it was on Android's splash, then in the middle of the ring.
              final markBox = _lerp(picture.width * splashIconMarkWidth / _markShare, 104, rise);
              final markCentre = Offset.lerp(inPicture(splashIconMarkMiddle), haloCentre, rise)!;
              final markTopLeft = markCentre - Offset((.5 + _markShiftX) * markBox, (.5 + _markShiftY) * markBox);
              // The name: under the mark as in Android's picture, then larger under the ring. Where Android showed
              // just the mark, it comes in at its place under the ring instead.
              final nameWidth = math.min(size.width * .6, 250.0);
              final nameTop = haloCentre.dy + halo / 2 + 40;
              final nameShown = withName ? 1.0 : _part(.35, .7);
              final nameBox = withName ? _lerp(picture.width * splashIconNameWidth, nameWidth, nameRise) : nameWidth;
              final nameMiddle = withName
                  ? _lerp(inPicture(splashIconNameMiddle).dy, nameTop + nameWidth * _wordmarkShape / 2, nameRise)
                  : nameTop + nameWidth * _wordmarkShape / 2 + 14 * (1 - nameShown);
              return Stack(
                children: [
                  Positioned.fill(
                    child: SplashBackdrop(shown: _part(0, .5), ripples: _loop.value, centre: haloCentre, ripplesFrom: halo / 2),
                  ),
                  // The glass ring and its turning gold arc, which says the app is loading.
                  Positioned(
                    left: haloCentre.dx - halo / 2 - 12,
                    top: haloCentre.dy - halo / 2 - 12,
                    child: Semantics(
                      label: 'Loading',
                      child: Opacity(
                        opacity: glass,
                        child: Transform.scale(
                          scale: .86 + .14 * glass,
                          child: SizedBox.square(
                            dimension: halo + 24,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                const GlassDisc(size: halo),
                                CustomPaint(
                                  size: const Size.square(halo + 24),
                                  painter: SpinnerRingPainter(turn: _loop.value * 2, track: const Color(0x1FFFFFFF), gold: champagneSoft, stroke: 3),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: markTopLeft.dx,
                    top: markTopLeft.dy,
                    child: ExcludeSemantics(
                      child: CustomPaint(
                        size: Size.square(markBox),
                        painter: const BrandMarkPainter(colour: _markIvory, goldFade: _markGold),
                      ),
                    ),
                  ),
                  // The name.
                  Positioned(
                    left: (size.width - nameBox) / 2,
                    top: nameMiddle - nameBox * _wordmarkShape / 2,
                    child: Opacity(
                      opacity: nameShown,
                      child: Semantics(
                        label: 'eLaundry Sewa',
                        image: true,
                        child: Image.asset('assets/wordmark-on-dark.png', width: nameBox, height: nameBox * _wordmarkShape, excludeFromSemantics: true),
                      ),
                    ),
                  ),
                  // The line about the service.
                  Positioned(
                    left: 24,
                    right: 24,
                    top: nameTop + nameWidth * _wordmarkShape + 16,
                    child: Opacity(
                      opacity: line,
                      child: Transform.translate(
                        offset: Offset(0, 10 * (1 - line)),
                        child: const Text(
                          'Doorstep laundry, done right',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xD9F8F4EC), fontSize: 15.5, fontWeight: FontWeight.w500, letterSpacing: .2),
                        ),
                      ),
                    ),
                  ),
                  // A gold bar that runs while the app loads, over the three steps of the service.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: padding.bottom + 36,
                    child: Opacity(
                      opacity: footer,
                      child: Column(
                        children: [
                          LoadingBar(phase: _loop.value * 2),
                          const SizedBox(height: 16),
                          const ExcludeSemantics(
                            child: Text(
                              'PICKUP  ·  CLEAN  ·  DELIVER',
                              style: TextStyle(color: Color(0x99F8F4EC), fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 2.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    ),
  );
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// The splash's background: Android's flat navy, fading into the header's navy-to-teal with a teal glow behind the
/// ring and slow ripples moving out from it, like water.
class SplashBackdrop extends StatelessWidget {
  const SplashBackdrop({super.key, this.shown = 1, this.ripples, required this.centre, this.ripplesFrom = 88});

  /// From 0 (flat navy) to 1 (the full background).
  final double shown;

  /// Where the ripples are, from 0 to 1; none when null.
  final double? ripples;
  final Offset centre;
  final double ripplesFrom;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: splashNavy,
    child: Opacity(
      opacity: shown,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-.7, -1),
                end: Alignment(.7, 1),
                colors: [navy, Color(0xFF0C3147), Color(0xFF0F5A61)],
                stops: [0, .55, 1],
              ),
            ),
          ),
          CustomPaint(painter: _GlowPainter(centre)),
          if (ripples != null)
            CustomPaint(
              painter: _RipplePainter(centre: centre, from: ripplesFrom, phase: ripples!),
            ),
        ],
      ),
    ),
  );
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter(this.centre);
  final Offset centre;

  @override
  void paint(Canvas canvas, Size size) {
    final teal = size.width * .85;
    canvas.drawCircle(
      centre,
      teal,
      Paint()
        ..shader = RadialGradient(colors: [deepTeal.withValues(alpha: .42), deepTeal.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: centre, radius: teal)),
    );
    final goldCentre = Offset(size.width * .5, size.height * 1.05);
    final gold = size.width * .9;
    canvas.drawCircle(
      goldCentre,
      gold,
      Paint()
        ..shader = RadialGradient(colors: [champagneSoft.withValues(alpha: .13), champagneSoft.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: goldCentre, radius: gold)),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.centre != centre;
}

class _RipplePainter extends CustomPainter {
  const _RipplePainter({required this.centre, required this.from, required this.phase});
  final Offset centre;
  final double from, phase;

  @override
  void paint(Canvas canvas, Size size) {
    final reach = size.width * .62;
    for (var i = 0; i < 3; i++) {
      final t = (phase + i / 3) % 1;
      canvas.drawCircle(
        centre,
        from + 14 + reach * t,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = ivory.withValues(alpha: .11 * (1 - t) * math.min(1, t * 6)),
      );
    }
  }

  @override
  bool shouldRepaint(_RipplePainter old) => old.phase != phase || old.centre != centre;
}

/// A frosted glass circle: a light sheen over the background, a fine bright edge and a soft shadow.
class GlassDisc extends StatelessWidget {
  const GlassDisc({super.key, required this.size, this.child});
  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0x26FFFFFF), Color(0x08FFFFFF)]),
      border: Border.all(color: const Color(0x33FFFFFF), width: 1.2),
      boxShadow: const [BoxShadow(color: Color(0x40000814), blurRadius: 40, offset: Offset(0, 18))],
    ),
    child: child,
  );
}

/// A short gold light running along a faint track, for "still loading" at the foot of the splash.
class LoadingBar extends StatelessWidget {
  const LoadingBar({super.key, required this.phase, this.width = 128});

  /// Where the light is; it crosses the track once per whole number.
  final double phase;
  final double width;

  @override
  Widget build(BuildContext context) {
    const light = 44.0;
    final t = Curves.easeInOut.transform(phase % 1);
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        width: width,
        height: 3,
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0x1FFFFFFF))),
            Positioned(
              left: -light + (width + light) * t,
              width: light,
              top: 0,
              bottom: 0,
              child: const DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0x00E3C58A), champagneSoft, Color(0x00E3C58A)])),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What shows when the app could not load at the start, usually because it can't reach the server: the splash's
/// background, a glass circle with the sign, what went wrong and a gold "Try again".
class StartupProblem extends StatelessWidget {
  const StartupProblem({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: splashNavy,
      body: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Positioned.fill(child: SplashBackdrop(centre: Offset(box.maxWidth / 2, box.maxHeight * .34))),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                child: Column(
                  children: [
                    SizedBox(height: box.maxHeight * .34 - 70 - MediaQuery.paddingOf(context).top),
                    const GlassDisc(size: 140, child: Icon(Icons.wifi_off_rounded, size: 52, color: champagneSoft)),
                    const SizedBox(height: 32),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, height: 1.3, letterSpacing: -.2),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Your orders and coins are safe. Try again in a moment.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xBFF8F4EC), fontSize: 14.5, height: 1.4),
                    ),
                    const Spacer(),
                    GoldButton(label: 'Try again', onPressed: onRetry),
                    const SizedBox(height: 18),
                    Opacity(opacity: .7, child: Image.asset('assets/wordmark-on-dark.png', width: 150, excludeFromSemantics: true)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The splash over the whole app while it starts, so the app can load, and change pages, underneath it. It stays for
/// at least [minimum] so the intro plays out, counted again from when Android's own splash leaves if that comes later,
/// then fades away.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.ready, required this.child, this.minimum = const Duration(milliseconds: 1700)});

  /// Whether the app has loaded.
  final bool ready;
  final Widget child;
  final Duration minimum;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _shownLongEnough = false, _gone = false;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _waitTheMinimum();
    nativeSplashDrawn.addListener(_nativeSplashLeaving);
  }

  void _waitTheMinimum() {
    _wait?.cancel();
    _wait = Timer(widget.minimum, () {
      if (mounted) setState(() => _shownLongEnough = true);
    });
  }

  /// Android's splash hid this until now, so the intro starts over: wait the minimum again, unless already leaving.
  void _nativeSplashLeaving() {
    if (_gone || widget.ready && _shownLongEnough) return;
    setState(() => _shownLongEnough = false);
    _waitTheMinimum();
  }

  @override
  void dispose() {
    _wait?.cancel();
    nativeSplashDrawn.removeListener(_nativeSplashLeaving);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final leaving = widget.ready && _shownLongEnough;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        Positioned.fill(child: widget.child),
        if (!_gone)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: leaving,
              child: ExcludeSemantics(
                excluding: leaving,
                child: AnimatedOpacity(
                  opacity: leaving ? 0 : 1,
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOut,
                  onEnd: () => setState(() => _gone = leaving),
                  // Outside the app's MaterialApp, so it brings its own screen size and text direction.
                  child: MediaQuery.fromView(
                    view: View.of(context),
                    child: const Directionality(textDirection: TextDirection.ltr, child: BrandLoader(intro: true)),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
