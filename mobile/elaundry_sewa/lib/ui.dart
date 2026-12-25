import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart' show HapticFeedback, SystemUiOverlayStyle;

import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'art.dart';
import 'models.dart';
import 'photos.dart';
import 'state.dart' show api;

// The eLaundry Sewa palette (premium redesign): midnight navy, deep teal, champagne gold and pearl white.
// "midnight" is the deep teal-navy of cards, selected tabs and toggles, as measured on the reference boards.
const midnight = Color(0xFF0B3C42);
const ivory = Color(0xFFFBF8F1);
const champagne = Color(0xFFE3AE45);
const deepGold = Color(0xFF9A6A1C);

/// Midnight navy: the dark end of headers, and words on gold.
const navy = Color(0xFF101E38);

/// Deep teal: links, icons and the light end of headers.
const deepTeal = Color(0xFF126D68);

/// The champagne of the brand board, for soft gold fills.
const champagneSoft = Color(0xFFE3C58A);

/// Buttons, links and selected things.
const brandBlue = midnight;

/// Icons and small accents.
const brandTeal = deepGold;

/// Highlights on dark backgrounds, such as coins.
const brandYellow = Color(0xFFF2C66B);
const ink = Color(0xFF132A2E);
const muted = Color(0xFF5E6B6E);
const coinGold = deepGold;

/// The app's typeface, bundled in assets/fonts (SIL Open Font License).
const brandFont = 'PlusJakartaSans';

/// The light grey behind pages, and the hairlines between things.
const pageGrey = Color(0xFFF3F6FA);
const hairline = Color(0xFFE3E8EF);

/// The gold of primary buttons: darker on the left, catching the light on the right.
const goldGradient = LinearGradient(colors: [Color(0xFFD3A65A), Color(0xFFE2BD78), Color(0xFFF1D9A6)], stops: [0, .55, 1]);

/// Headers: midnight navy into deep teal.
const headerGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [navy, Color(0xFF0B3A4C), Color(0xFF0E5560)]);

/// Paints a filled button in the gold gradient, with a shine on the top half; disabled buttons stay plain.
Widget goldButtonBackground(BuildContext context, Set<WidgetState> states, Widget? child) {
  if (states.contains(WidgetState.disabled)) return child!;
  final radius = BorderRadius.circular(14);
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: radius,
      gradient: goldGradient,
      border: Border.all(color: const Color(0xFFF4E2BC)),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: .3), Colors.white.withValues(alpha: 0)],
          stops: const [0, .55],
        ),
      ),
      child: child,
    ),
  );
}

/// For a filled button that keeps its own colour instead of the gold.
Widget plainButtonBackground(BuildContext context, Set<WidgetState> states, Widget? child) => child!;

ThemeData appTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: midnight,
    primary: midnight,
    secondary: deepGold,
    surface: Colors.white,
    // Selected chips and segments take a soft gold, not the seed's lavender.
    secondaryContainer: const Color(0xFFF1E6CF),
    onSecondaryContainer: midnight,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return ThemeData(
    colorScheme: scheme,
    fontFamily: brandFont,
    scaffoldBackgroundColor: pageGrey,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0.5,
      shadowColor: hairline,
      titleTextStyle: TextStyle(fontFamily: brandFont, color: ink, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -.3),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: hairline),
      ),
    ),
    // Primary buttons are champagne gold with navy words, as on the brand board.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: shape,
        backgroundColor: const Color(0xFFE2BD78),
        foregroundColor: navy,
        backgroundBuilder: goldButtonBackground,
        textStyle: const TextStyle(fontFamily: brandFont, fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: shape,
        side: const BorderSide(color: midnight, width: 1.2),
        foregroundColor: midnight,
        textStyle: const TextStyle(fontFamily: brandFont, fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFFA8741F),
        textStyle: const TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFCFD6DF)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: midnight, width: 1.6),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 66,
      indicatorColor: const Color(0xFFF3EBDB),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: brandFont,
          fontSize: 11.5,
          color: states.contains(WidgetState.selected) ? ink : muted,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(color: states.contains(WidgetState.selected) ? midnight : muted)),
    ),
    chipTheme: const ChipThemeData(
      shape: StadiumBorder(side: BorderSide(color: hairline)),
      backgroundColor: Colors.white,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: midnight,
      contentTextStyle: TextStyle(fontFamily: brandFont, color: Colors.white),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: deepGold),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: midnight,
      foregroundColor: ivory,
      elevation: 3,
      extendedTextStyle: TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w700, fontSize: 15),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: midnight,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: hairline),
        textStyle: const TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

/// The eLaundry Sewa mark (the "e" with two waves), drawn from brand/mark.svg so it stays sharp at any size.
/// [wave] runs from 0 to 1 and shows that much of the gold wave, left to right, for the loader. With [goldFade] the gold
/// wave runs from its first colour on the left to its second on the right, as in the app icon, in place of [gold].
class BrandMarkPainter extends CustomPainter {
  const BrandMarkPainter({required this.colour, this.gold = champagne, this.goldFade, this.wave = 1});
  final Color colour, gold;
  final (Color, Color)? goldFade;
  final double wave;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200, size.height / 200);
    final ring = Path()
      ..moveTo(181, 103)
      ..arcToPoint(const Offset(158, 157), radius: const Radius.circular(81), largeArc: true, clockwise: false)
      ..lineTo(150, 148.5)
      ..arcToPoint(const Offset(41.6, 103), radius: const Radius.circular(66.5))
      ..cubicTo(41.6, 64, 70, 33, 108, 33)
      ..cubicTo(145, 33, 172.5, 60, 174, 96)
      ..close();
    final upper = Path()
      ..moveTo(34, 120)
      ..cubicTo(52, 82, 88, 70, 119, 88)
      ..cubicTo(143, 102, 160, 107, 174, 93)
      ..lineTo(181, 101)
      ..cubicTo(180, 127, 140, 131, 111, 115)
      ..cubicTo(83, 98, 58, 101, 34, 128)
      ..close();
    final lower = Path()
      ..moveTo(57, 133)
      ..cubicTo(73, 114, 91, 111, 111, 122)
      ..cubicTo(132, 133, 148, 136, 163, 128)
      ..cubicTo(146, 149, 124, 146, 104, 135)
      ..cubicTo(87, 126, 72, 125, 57, 133)
      ..close();
    final paint = Paint()..color = colour;
    canvas
      ..drawPath(ring, paint)
      ..drawPath(upper, paint)
      ..save()
      ..clipRect(Rect.fromLTRB(55, 100, 55 + 110 * wave.clamp(0, 1), 150))
      ..drawPath(lower, _goldPaint())
      ..restore();
  }

  Paint _goldPaint() {
    final fade = goldFade;
    if (fade == null) return Paint()..color = gold;
    return Paint()..shader = LinearGradient(colors: [fade.$1, fade.$2]).createShader(const Rect.fromLTRB(57, 111, 163, 149));
  }

  @override
  bool shouldRepaint(BrandMarkPainter old) => old.colour != colour || old.gold != gold || old.goldFade != goldFade || old.wave != wave;
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 48, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'eLaundry Sewa',
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: BrandMarkPainter(colour: onDark ? ivory : midnight),
    ),
  );
}

/// The mark inside a turning gold ring, its gold wave washing in and out: the app's own loading sign.
class BrandSpinner extends StatefulWidget {
  const BrandSpinner({super.key, this.size = 56, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  State<BrandSpinner> createState() => _BrandSpinnerState();
}

class _BrandSpinnerState extends State<BrandSpinner> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mark = widget.size * .64;
    return Semantics(
      label: 'Loading',
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _turn,
          builder: (context, _) => Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(widget.size),
                painter: SpinnerRingPainter(
                  turn: _turn.value,
                  track: widget.onDark ? const Color(0x1FFFFFFF) : midnight.withValues(alpha: .09),
                  gold: widget.onDark ? champagneSoft : const Color(0xFFD3A65A),
                  stroke: math.max(2, widget.size * .055),
                ),
              ),
              // The mark sits a little below the middle of its square, so it is nudged up.
              Transform.translate(
                offset: Offset(0, -.015 * mark),
                child: CustomPaint(
                  size: Size.square(mark),
                  painter: BrandMarkPainter(colour: widget.onDark ? ivory : midnight, wave: .35 + .65 * (.5 - .5 * math.cos(2 * math.pi * _turn.value))),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A faint circle with a gold arc running round it, its tail fading out, which grows and shrinks as it turns.
/// [turn] counts whole turns.
class SpinnerRingPainter extends CustomPainter {
  const SpinnerRingPainter({required this.turn, required this.track, required this.gold, this.stroke = 3});
  final double turn, stroke;
  final Color track, gold;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.shortestSide / 2 - stroke / 2);
    canvas.drawCircle(
      rect.center,
      rect.width / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    final sweep = math.pi * (.45 + .55 * (.5 - .5 * math.cos(2 * math.pi * turn)));
    final start = 2 * math.pi * turn - math.pi / 2;
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: [gold.withValues(alpha: 0), gold],
          stops: [0, sweep / (2 * math.pi)],
          transform: GradientRotation(start),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(SpinnerRingPainter old) => old.turn != turn || old.track != track || old.gold != gold || old.stroke != stroke;
}

/// The loader in the middle of a page while its content loads.
class PageLoader extends StatelessWidget {
  const PageLoader({super.key, this.size = 60});
  final double size;

  @override
  Widget build(BuildContext context) => Center(child: BrandSpinner(size: size));
}

/// A grey block that stands in for content while it loads.
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, this.width, required this.height, this.radius = 12});
  final double? width;
  final double height, radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(color: const Color(0xFFE6E9EE), borderRadius: BorderRadius.circular(radius)),
  );
}

/// Frosted white glass: nearly white, a bright translucent rim and a soft navy shadow. The card of every page.
BoxDecoration softCard({double radius = 18}) => BoxDecoration(
  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white, Color(0xF7FBFCFE)]),
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: const Color(0xFFE8EDF3)),
  boxShadow: const [
    BoxShadow(color: Color(0x12101E38), blurRadius: 20, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x08101E38), blurRadius: 3, offset: Offset(0, 1)),
  ],
);

/// The same glass, by its design-system name.
BoxDecoration glassCard({double radius = 20}) => softCard(radius: radius);

/// Shrinks a little while pressed, so taps feel physical.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (widget.onTap != null && down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => _set(true),
    onTapUp: (_) => _set(false),
    onTapCancel: () => _set(false),
    onTap: widget.onTap == null
        ? null
        : () {
            HapticFeedback.selectionClick();
            widget.onTap!();
          },
    child: AnimatedScale(scale: _down ? .97 : 1, duration: const Duration(milliseconds: 120), curve: Curves.easeOut, child: widget.child),
  );
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
}

Future<bool> confirm(BuildContext context, {required String title, required String text, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Back')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// The trimmed text, or null when cancelled.
Future<String?> askText(BuildContext context, {required String title, String initial = '', int maxLength = 80, String? label, String action = 'Save'}) {
  var text = initial;
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        maxLength: maxLength,
        decoration: InputDecoration(labelText: label),
        onChanged: (v) => text = v,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, text.trim().isEmpty ? null : text.trim()), child: Text(action)),
      ],
    ),
  );
}

class ShopLogo extends StatelessWidget {
  const ShopLogo(this.path, {super.key, required this.size});

  /// As sent by the server, or null when the laundry has no logo.
  final String? path;
  final double size;

  @override
  Widget build(BuildContext context) {
    final blank = Container(
      color: brandTeal.withValues(alpha: .12),
      alignment: Alignment.center,
      child: Icon(Icons.storefront_outlined, color: brandTeal, size: size * .5),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .22),
      child: SizedBox.square(
        dimension: size,
        child: path == null
            ? blank
            : Image.network('$apiBaseUrl/api/mobile/$path', fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => blank),
      ),
    );
  }
}

/// Runs an action once at a time, shows progress in the button and errors as a message.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.icon, this.tonal = false, this.gold = false});
  final String label;
  final IconData? icon;

  /// The gold bar of the welcome and sign-in pages.
  final bool gold;

  /// A quieter look, for a screen's second action.
  final bool tonal;
  final Future<void> Function()? onPressed;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.gold) return GoldButton(label: widget.label, busy: _busy, onPressed: _busy || widget.onPressed == null ? null : _run);
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: widget.tonal
            ? FilledButton.styleFrom(backgroundColor: const Color(0xFFF1E6CF), foregroundColor: navy, backgroundBuilder: plainButtonBackground)
            : null,
        onPressed: _busy || widget.onPressed == null ? null : _run,
        child: _busy
            ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)],
                  Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
                ],
              ),
      ),
    );
  }
}

class ErrorNote extends StatelessWidget {
  const ErrorNote({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyNote(
    icon: Icons.cloud_off_rounded,
    title: message,
    action: OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
  );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.icon, required this.title, this.detail, this.action});
  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: brandTeal),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: ink),
            ),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: muted),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

/// Loads a list, with pull to refresh, an error state and an empty state.
class LoadedList<T> extends StatefulWidget {
  const LoadedList({super.key, required this.load, required this.itemBuilder, required this.empty});
  final Future<List<T>> Function() load;
  final Widget Function(BuildContext, T item, VoidCallback reload) itemBuilder;
  final Widget empty;

  @override
  State<LoadedList<T>> createState() => _LoadedListState<T>();
}

class _LoadedListState<T> extends State<LoadedList<T>> {
  List<T>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.load();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (_items == null) {
        setState(() => _error = e.message);
      } else {
        showMessage(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return ErrorNote(message: _error!, onRetry: _load);
    final items = _items;
    if (items == null) return const PageLoader();
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? LayoutBuilder(
              builder: (_, c) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(height: c.maxHeight, child: widget.empty),
              ),
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, i) => widget.itemBuilder(context, items[i], _load),
            ),
    );
  }
}

class Stars extends StatelessWidget {
  const Stars(this.count, {super.key, this.size = 18});
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count of 5 stars',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [for (var i = 1; i <= 5; i++) Icon(i <= count ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: coinGold)],
    ),
  );
}

/// An offer's picture, or an icon when it has none.
class OfferPicture extends StatelessWidget {
  const OfferPicture(this.offer, {super.key, this.icon = Icons.local_offer_outlined, this.fit = BoxFit.cover});
  final Offer offer;
  final IconData icon;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final blank = Container(
      color: brandTeal.withValues(alpha: .12),
      alignment: Alignment.center,
      child: Icon(icon, color: brandTeal, size: 36),
    );
    return offer.picture == null
        ? blank
        : Image.network('$apiBaseUrl/api/mobile/${offer.picture}', fit: fit, excludeFromSemantics: true, errorBuilder: (_, _, _) => blank);
  }
}

class CountStepper extends StatelessWidget {
  const CountStepper({super.key, required this.count, required this.onChanged});
  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: count == 1 ? 'Remove' : 'One less',
          icon: Icon(count == 1 ? Icons.delete_outline_rounded : Icons.remove_circle_outline_rounded),
          onPressed: () => onChanged(count - 1),
        ),
        SizedBox(
          width: 24,
          child: Text(
            '$count',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(tooltip: 'One more', icon: const Icon(Icons.add_circle_outline_rounded), onPressed: count >= 99 ? null : () => onChanged(count + 1)),
      ],
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -.3, color: ink),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.amount, {super.key, this.bold = false});
  final String label;
  final num amount;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: bold ? 17 : 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w400, color: bold ? ink : muted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(rupees(amount), style: style),
        ],
      ),
    );
  }
}

class PremiumBadge extends StatelessWidget {
  const PremiumBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: brandYellow.withValues(alpha: .45), borderRadius: BorderRadius.circular(20)),
    child: const Text(
      'Premium',
      style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

/// Where a job is, with one colour for each stage in every app: blue new, gold pickup, purple cleaning,
/// green ready, teal out for delivery, red overdue or with a problem.
enum JobStage {
  newJob('New job', 'New', Color(0xFF3B82F6), Icons.fiber_new_rounded),
  pickup('Pickup pending', 'Pickup', Color(0xFFC9913A), Icons.directions_bike_rounded),
  cleaning('In cleaning', 'Cleaning', Color(0xFF8B5CF6), Icons.local_laundry_service_rounded),
  ready('Ready for collection', 'Ready', Color(0xFF16A34A), Icons.inventory_2_rounded),
  delivery('Out for delivery', 'Delivery', Color(0xFF0891B2), Icons.local_shipping_rounded),
  overdue('Overdue', 'Overdue', Color(0xFFDC2626), Icons.error_outline_rounded),
  done('Completed', 'Done', Color(0xFF3F8F6A), Icons.check_circle_rounded),
  stopped('Cancelled', 'Cancelled', Color(0xFF8A94A6), Icons.block_rounded);

  const JobStage(this.label, this.short, this.colour, this.icon);
  final String label;

  /// One word, for tight places such as the pipeline on Home.
  final String short;
  final Color colour;
  final IconData icon;

  /// The stage an order is in; with [late], an overdue job shows red ahead of its stage.
  static JobStage of(Order o, {bool late = true}) {
    if (late && o.overdue) return overdue;
    return switch (o.status) {
      'Confirmed' => newJob,
      'ForPickup' => pickup,
      'PickedUp' || 'Washing' => cleaning,
      'Ready' => ready,
      'InDelivery' => delivery,
      'Completed' => done,
      'Cancelled' || 'PaymentFailed' => stopped,
      _ => newJob,
    };
  }
}

/// A small coloured chip, a dot and a word, in a stage colour.
class StageChip extends StatelessWidget {
  const StageChip({super.key, required this.label, required this.colour});
  StageChip.of(JobStage stage, {super.key, String? label}) : label = label ?? stage.label, colour = stage.colour;
  final String label;
  final Color colour;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: colour.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: colour.withValues(alpha: .25)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Color.lerp(colour, Colors.black, .25), fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    // The customer's wording, in the stage's colour; red is kept for the laundry, which has to act on it.
    final color = JobStage.of(order, late: false).colour;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            order.statusLabel,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order, required this.onTap, this.footer, this.subtitle});
  final Order order;
  final VoidCallback? onTap;
  final Widget? footer;
  final String? subtitle;

  /// A line icon for where the order is.
  static IconData iconFor(Order o) => switch (o.status) {
    'Confirmed' => Icons.receipt_long_outlined,
    'ForPickup' || 'InDelivery' => Icons.local_shipping_outlined,
    'PickedUp' || 'Washing' => Icons.local_laundry_service_outlined,
    'Ready' => Icons.inventory_2_outlined,
    'Completed' => Icons.check_circle_outline_rounded,
    _ => Icons.shopping_bag_outlined,
  };

  @override
  Widget build(BuildContext context) {
    Widget fact(IconData icon, String text, {bool strong = false}) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: strong ? deepGold : muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: strong ? deepGold : ink, fontWeight: strong ? FontWeight.w700 : FontWeight.w500, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: softCard(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(color: Color(0xFFF2F4F8), shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: Icon(iconFor(order), color: midnight, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order.number,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink),
                          ),
                          Text(
                            [?subtitle, '${order.pieces} pieces'].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      rupees(order.amount),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: ink),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                StatusPill(order),
                if (order.pickupText != null)
                  fact(
                    Icons.schedule_rounded,
                    'Pickup ${order.pickupNow ? order.pickupText!.toLowerCase() : order.pickupText}',
                    strong: order.pickupNow && order.active,
                  ),
                if (order.delivery != null) fact(Icons.local_shipping_outlined, '${order.atCounter ? 'Ready' : 'Delivery'} ${order.delivery!.label}'),
                if (footer != null) ...[const SizedBox(height: 12), footer!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Items, care preferences and instructions: the same for customer and servicer.
class OrderContents extends StatelessWidget {
  const OrderContents(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: softCard(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Items (${order.pieces})',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5, color: ink),
          ),
          const SizedBox(height: 6),
          for (final (n, i) in order.items.indexed) ...[
            if (n > 0) const Divider(height: 1, color: hairline),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  // The customer's photo of it when there is one (tap to see it whole), else the garment picture.
                  if (i.photoPath(order.id) case final path?)
                    Semantics(
                      button: true,
                      label: 'Photo of ${i.name}',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => showSignedInPhoto(context, path, title: i.name),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ClipRRect(borderRadius: BorderRadius.circular(12), child: SignedInPhoto(path, size: 56)),
                            Positioned(
                              right: -3,
                              bottom: -3,
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: deepTeal,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.5),
                                ),
                                child: const Icon(Icons.zoom_in_rounded, size: 12, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(color: const Color(0xFFF3F1EC), borderRadius: BorderRadius.circular(12)),
                      alignment: Alignment.center,
                      child: ItemPhoto(i.name, size: 46),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          i.name,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: ink),
                        ),
                        Text('${i.count} × ${rupees(i.price)}', style: const TextStyle(color: muted, fontSize: 12.5)),
                        if (i.note?.isNotEmpty ?? false)
                          Text(
                            'Note: ${i.note}',
                            style: const TextStyle(color: Color(0xFF14636A), fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    rupees(i.price * i.count),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 20, color: hairline),
          // Clothes + delivery + platform fee − coins = total, so the bill adds up line by line.
          if ((order.deliveryFee ?? 0) > 0) AmountRow('Pickup and delivery', order.deliveryFee!),
          if ((order.platformFee ?? 0) > 0) AmountRow('Platform fee', order.platformFee!),
          if (order.discount > 0) AmountRow('Paid with coins', -order.discount),
          AmountRow('Total (${order.payment.toLowerCase()})', order.amount, bold: true),
          if (order.preferences.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [for (final p in order.preferences) Chip(label: Text(p), visualDensity: VisualDensity.compact)],
            ),
          ],
          if (order.instructions != null) ...[
            const SizedBox(height: 12),
            const Text('Instructions', style: TextStyle(fontWeight: FontWeight.w700)),
            Text(order.instructions!),
          ],
          if (order.donatePieces > 0 || (order.donatedPieces ?? 0) > 0) ...[const SizedBox(height: 12), DonationNote(order)],
        ],
      ),
    );
  }
}

/// Old clothes given away with this order: still to collect, or collected (with the coins it earned).
class DonationNote extends StatelessWidget {
  const DonationNote(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final given = order.donatedPieces;
    String pieces(int n) => '$n old ${n == 1 ? 'piece' : 'pieces'}';
    final text = given == null
        ? 'Donating ${pieces(order.donatePieces)}, collected with the pickup'
        : given == 0
        ? 'No donated clothes were collected'
        : 'Donated ${pieces(given)}${order.donationCoins > 0 ? ' · +${order.donationCoins} coins' : ''}. Thank you!';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF8F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFB7E2C6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.volunteer_activism_rounded, color: Color(0xFF1A8F4C), size: 22),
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
}

/// A photo from the server that only certain signed-in people may see, such as the clothes' photos on an order,
/// so it is loaded with the sign-in.
class SignedInPhoto extends StatelessWidget {
  const SignedInPhoto(this.path, {super.key, this.size, this.fit = BoxFit.cover});
  final String path;
  final double? size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.network(
    api.url(path),
    headers: api.authHeaders,
    width: size,
    height: size,
    fit: fit,
    cacheWidth: size == null ? null : (size! * 3).round(),
    loadingBuilder: (_, child, progress) => progress == null
        ? child
        : Container(
            width: size,
            height: size,
            color: ivory,
            alignment: Alignment.center,
            child: const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ),
    errorBuilder: (_, _, _) => Container(
      width: size,
      height: size,
      color: ivory,
      child: const Icon(Icons.broken_image_outlined, color: muted),
    ),
  );
}

/// A [SignedInPhoto] across the whole screen, to zoom into.
Future<void> showSignedInPhoto(BuildContext context, String path, {String? title}) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: title == null ? null : Text(title)),
      body: InteractiveViewer(
        maxScale: 5,
        child: Center(child: SignedInPhoto(path, fit: BoxFit.contain)),
      ),
    ),
  ),
);

/// A picture for an item: the customer's own photo when there is one, otherwise an icon for its kind.
class ItemPicture extends StatelessWidget {
  const ItemPicture({super.key, required this.item, this.photo, this.size = 52, this.onTap});
  final CatalogItem item;
  final String? photo;
  final double size;
  final VoidCallback? onTap;

  static IconData iconFor(CatalogItem item) {
    final text = '${item.name} ${item.category} ${item.service}'.toLowerCase();
    bool has(List<String> words) => words.any(text.contains);
    if (has(['shoe', 'sneaker', 'boot', 'sandal', 'footwear'])) return Icons.roller_skating_outlined;
    if (has(['bed', 'blanket', 'pillow', 'quilt', 'duvet', 'household', 'towel', 'sheet'])) return Icons.bed_outlined;
    if (has(['curtain'])) return Icons.curtains_outlined;
    if (has(['suit', 'coat', 'blazer', 'jacket', 'dry'])) return Icons.dry_cleaning_outlined;
    if (has(['iron', 'press', 'polish'])) return Icons.iron_outlined;
    if (has(['kid', 'child', 'baby'])) return Icons.child_care_outlined;
    return Icons.checkroom_rounded;
  }

  @override
  Widget build(BuildContext context) {
    // A picture of the kind of clothing until the customer adds a photo of their own.
    final placeholder = Container(
      width: size,
      height: size,
      color: ivory,
      alignment: Alignment.center,
      child: ItemPhoto(item.name, size: size * .82),
    );
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: photo == null
          ? placeholder
          : Image.file(
              File(photo!),
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: (size * 3).round(),
              // The phone may have cleared an old photo.
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
    if (onTap == null) return Semantics(label: item.name, image: true, child: picture);
    return Semantics(
      button: true,
      label: photo == null ? 'Add a photo of ${item.name}' : 'Photo of ${item.name}',
      child: InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap, child: picture),
    );
  }
}

class PillNavItem {
  const PillNavItem(this.icon, this.selectedIcon, this.label, {this.badge = 0});
  final IconData icon, selectedIcon;
  final String label;

  /// A count shown on the icon, such as pieces in the cart; none when 0.
  final int badge;
}

/// The unselected tabs: dark outline icons and labels.
const _navInk = Color(0xFF34474A);

/// The tabs as a white pill floating above the bottom of the screen, with the chosen one highlighted.
class PillNavBar extends StatelessWidget {
  const PillNavBar({super.key, required this.items, required this.selected, required this.onSelected, this.background = pageGrey, this.dark = false});
  final List<PillNavItem> items;
  final int selected;
  final ValueChanged<int> onSelected;
  final Color background;

  /// Kept for the vendor and admin apps; every bar now shows the selected tab in teal with a gold icon.
  final bool dark;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: background,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Container(
        height: 68,
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 2),
        padding: const EdgeInsets.all(6),
        // Frosted white glass with a bright rim, as in the reference.
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0xFFF7F8F8)]),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFE6EAEA)),
          boxShadow: const [BoxShadow(color: Color(0x240B3C42), blurRadius: 22, offset: Offset(0, 8))],
        ),
        child: Row(
          children: [
            for (final (i, item) in items.indexed)
              Expanded(
                // The selected tab is a little wider so its label fits inside the pill on narrow phones.
                flex: i == selected ? 13 : 10,
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  label: item.badge > 0 ? '${item.label}, ${item.badge}' : item.label,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelected(i);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(
                        gradient: i == selected
                            ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A6B72), midnight])
                            : null,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: i == selected ? const [BoxShadow(color: Color(0x400B3C42), blurRadius: 10, offset: Offset(0, 4))] : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Badge(
                            isLabelVisible: item.badge > 0,
                            backgroundColor: deepGold,
                            label: Text('${item.badge}'),
                            child: Icon(i == selected ? item.selectedIcon : item.icon, color: i == selected ? brandYellow : _navInk, size: 25),
                          ),
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                item.label,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: i == selected ? Colors.white : _navInk,
                                  fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// A clothing item as a white card: its picture on a soft panel, the name and lines (service, price) under it,
/// and [action] (an Add button) across the bottom, as in the redesign reference.
class PictureTile extends StatelessWidget {
  const PictureTile({super.key, required this.name, this.lines = const [], this.action, this.badge, this.onTap});
  final String name;

  /// Lines under the name, such as the service and the price.
  final List<Widget> lines;
  final Widget? action;

  /// A short gold label on the picture's corner, such as "Save 20%".
  final String? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: softCard(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1.15,
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF7F5F0), Color(0xFFEDEAE2)]),
                    ),
                    alignment: Alignment.center,
                    child: ItemPhoto(name, size: box.maxHeight * .86),
                  ),
                  if (badge != null)
                    Positioned(
                      left: 0,
                      top: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: const BoxDecoration(
                          color: midnight,
                          borderRadius: BorderRadius.only(topLeft: Radius.circular(12), bottomRight: Radius.circular(10)),
                        ),
                        child: Text(
                          badge!,
                          style: const TextStyle(color: brandYellow, fontSize: 10.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: ink, height: 1.2),
          ),
          ...lines,
          if (action != null) ...[const SizedBox(height: 8), Center(child: action!)],
        ],
      ),
    ),
  );
}

/// Tiles in even columns: three on a phone, more on a wider screen.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.minTileWidth = 100});
  final List<Widget> children;
  final double minTileWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 12.0;
      final columns = ((box.maxWidth + gap) / (minTileWidth + gap)).floor().clamp(2, 6);
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: 18,
        children: [for (final c in children) SizedBox(width: width, child: c)],
      );
    },
  );
}

/// A group heading over tiles, such as a category.
class GroupTitle extends StatelessWidget {
  const GroupTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 22, 0, 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: ink, letterSpacing: -.3),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Add on a tile: cream with a gold edge, turning into − count + once the item is in the cart.
class AddButton extends StatelessWidget {
  const AddButton({super.key, required this.count, required this.onAdd, required this.onChanged, this.label = 'item', this.wide = false});
  final int count;
  final VoidCallback onAdd;
  final ValueChanged<int> onChanged;

  /// For screen readers: "Add shirt".
  final String label;

  /// Fills the width it is given, as under a picture card.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    if (count == 0) {
      return Semantics(
        button: true,
        label: 'Add $label',
        excludeSemantics: true,
        child: GoldOutlineButton(label: 'Add', onTap: onAdd, wide: wide),
      );
    }
    Widget step(IconData icon, String tip, int to, {bool filled = false}) => Material(
      color: filled ? champagne : const Color(0xFFFDF6E4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: champagne),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => onChanged(to),
        child: Tooltip(
          message: tip,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(icon, size: 18, color: filled ? Colors.white : deepGold),
          ),
        ),
      ),
    );
    // Shrinks to fit a narrow tile.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          step(Icons.remove_rounded, 'One less $label', count - 1),
          SizedBox(
            width: 32,
            child: Text(
              '$count',
              textAlign: TextAlign.center,
              semanticsLabel: '$count of $label',
              style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
          step(Icons.add_rounded, 'One more $label', count + 1, filled: true),
        ],
      ),
    );
  }
}

/// The reference's Add: a cream button with a gold edge and dark gold text.
class GoldOutlineButton extends StatelessWidget {
  const GoldOutlineButton({super.key, required this.label, required this.onTap, this.wide = false});
  final String label;
  final VoidCallback? onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFFDF6E4),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: champagne, width: 1.2),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        width: wide ? double.infinity : null,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        alignment: wide ? Alignment.center : null,
        child: Text(
          label,
          style: const TextStyle(color: Color(0xFF6B4A12), fontWeight: FontWeight.w700, fontSize: 13.5),
        ),
      ),
    ),
  );
}

/// A gold pill with dark text and an optional arrow, for the main action on a teal card ("Book pickup →").
class GoldPillButton extends StatelessWidget {
  const GoldPillButton({super.key, required this.label, required this.onTap, this.arrow = true, this.icon});
  final String label;
  final VoidCallback? onTap;
  final bool arrow;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [Color(0xFFF7D78E), champagne]),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: midnight), const SizedBox(width: 6)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: midnight, fontWeight: FontWeight.w800, fontSize: 14),
            ),
          ),
          if (arrow) ...[const SizedBox(width: 6), const Icon(Icons.arrow_forward_rounded, size: 18, color: midnight)],
        ],
      ),
    ),
  );
}

/// The brand's teal, light at the top left: headers and feature cards.
const tealGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0D5163), Color(0xFF073A4A), Color(0xFF03232E)]);

/// A teal feature card with a soft gold rim, as the reference's hero, deals and coin cards.
class TealCard extends StatelessWidget {
  const TealCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(18), this.radius = 20});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: tealGradient,
        border: Border.all(color: champagne.withValues(alpha: .45)),
        boxShadow: const [BoxShadow(color: Color(0x330B3C42), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: child,
    );
    return onTap == null ? card : Pressable(onTap: onTap, child: card);
  }
}

/// The logo and name in white, with the header's buttons (bell, coins) at the end.
class BrandBar extends StatelessWidget {
  const BrandBar({super.key, this.actions = const [], this.dark = false});
  final List<Widget> actions;

  /// Teal text on a light page, as on the account page.
  final bool dark;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      // The "e" mark and the name in live text, which shortens to leave room for the buttons.
      ExcludeSemantics(child: BrandMark(size: 42, onDark: !dark)),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          'eLaundry Sewa',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: dark ? midnight : Colors.white, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.2),
        ),
      ),
      for (final a in actions) ...[const SizedBox(width: 10), a],
    ],
  );
}

/// The partner and admin header on every page: the mark and "eLaundry Sewa" over [label], on navy that deepens into teal.
/// With a [title], a pearl sheet rises under it carrying the page's name, and a back arrow when the page can go back.
class PartnerAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PartnerAppBar({super.key, this.title, this.label = 'Partner', this.actions = const []});
  final String? title;
  final String label;
  final List<Widget> actions;

  static const _bar = 62.0, _sheet = 54.0;

  @override
  Size get preferredSize => Size.fromHeight(_bar + (title == null ? 0 : _sheet));

  @override
  Widget build(BuildContext context) {
    final back = title != null && (ModalRoute.of(context)?.canPop ?? false);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [navy, Color(0xFF0D2C44)]),
        ),
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
        child: Column(
          children: [
            SizedBox(
              height: _bar,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
                child: Row(
                  children: [
                    const ExcludeSemantics(child: BrandMark(size: 40, onDark: true)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'eLaundry Sewa',
                              maxLines: 1,
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, height: 1.1),
                            ),
                            Text(
                              label,
                              maxLines: 1,
                              style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 15, fontWeight: FontWeight.w600, height: 1.15),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconTheme(
                      data: const IconThemeData(color: Colors.white),
                      child: Row(mainAxisSize: MainAxisSize.min, children: actions),
                    ),
                  ],
                ),
              ),
            ),
            if (title != null)
              Container(
                height: _sheet,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: EdgeInsets.fromLTRB(back ? 4 : 18, 6, 12, 0),
                child: Row(
                  children: [
                    if (back)
                      IconButton(
                        tooltip: 'Back',
                        icon: const Icon(Icons.arrow_back_rounded, color: ink),
                        onPressed: () => Navigator.maybePop(context),
                      ),
                    Expanded(
                      child: Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: ink, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -.2),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The coin balance as a gold pill, opening the rewards.
class CoinPill extends StatelessWidget {
  const CoinPill({super.key, required this.balance, required this.onTap});
  final int balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$balance coins, open rewards',
    excludeSemantics: true,
    child: Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(colors: [Color(0xFFFBE3A6), Color(0xFFEFC25E)]),
          border: Border.all(color: const Color(0xFFD9A23C)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Photo(Photos.coin, size: 24),
            const SizedBox(width: 6),
            Text(
              '$balance',
              style: const TextStyle(color: Color(0xFF3D2A06), fontWeight: FontWeight.w800, fontSize: 14.5),
            ),
          ],
        ),
      ),
    ),
  );
}

/// "See all" in the brand's teal, beside a section title.
class SeeAll extends StatelessWidget {
  const SeeAll({super.key, required this.onTap, this.label = 'See all'});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: const Color(0xFF14636A),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 6),
    ),
    child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
  );
}

/// A row on a white card: an icon or picture, a title and a line, and a chevron (or [trailing]).
class MenuRow extends StatelessWidget {
  const MenuRow({super.key, this.icon, this.art, this.photo, required this.title, this.subtitle, this.onTap, this.trailing});
  final IconData? icon;
  final Art? art;

  /// A picture from assets/ui, on a cream tile.
  final String? photo;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          if (photo != null)
            Container(width: 52, height: 52, decoration: creamTile(radius: 14), alignment: Alignment.center, child: Photo(photo!, size: 44))
          else if (art != null)
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: const Color(0xFFFDF3DD), borderRadius: BorderRadius.circular(14)),
              alignment: Alignment.center,
              child: ArtImage(art!, size: 32),
            )
          else if (icon != null)
            // Rounded icons on a soft teal tile, as on the boards.
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: const Color(0xFFE8F2F1), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: deepTeal, size: 22),
            ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: ink),
                ),
                if (subtitle != null) Text(subtitle!, style: const TextStyle(color: muted, fontSize: 12.5, height: 1.3)),
              ],
            ),
          ),
          trailing ?? (onTap == null ? const SizedBox.shrink() : const Icon(Icons.chevron_right_rounded, color: ink)),
        ],
      ),
    ),
  );
}

/// Rows on one white card with hairlines between them.
class MenuCard extends StatelessWidget {
  const MenuCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: softCard(radius: 16),
    child: Column(
      children: [
        for (final (i, c) in children.indexed) ...[if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: hairline), c],
      ],
    ),
  );
}

/// A warm cream tile for photos of clothes and services, as on the home page.
BoxDecoration creamTile({double radius = 14}) => BoxDecoration(
  borderRadius: BorderRadius.circular(radius),
  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFBF7F0), Color(0xFFF2EADC)]),
  border: Border.all(color: const Color(0xFFEDE3D1)),
);

/// Keeps a floating bar or button out of the way of the page: it slides away while they scroll down,
/// and comes back when they scroll up or stop. With [revealAfter], it stays hidden near the top of the
/// page too, and shows only once they have scrolled that far.
/// Wrap the scrolling page in [listen] and the bar in [hide]; dispose it with the page's state.
class ScrollHider extends ValueNotifier<bool> {
  ScrollHider({this.revealAfter = 0}) : super(revealAfter <= 0);

  /// How far down, in pixels, the page must be before the bar shows.
  final double revealAfter;

  bool _onScroll(UserScrollNotification n) {
    // Only the page itself: not a row of pictures scrolled sideways inside it.
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final far = n.metrics.pixels >= revealAfter;
    value = switch (n.direction) {
      ScrollDirection.reverse => false,
      ScrollDirection.forward || ScrollDirection.idle => far,
    };
    return false;
  }

  /// Shows the bar again, as when they switch to another tab.
  void reset() => value = revealAfter <= 0;

  Widget listen(Widget page) => NotificationListener<UserScrollNotification>(onNotification: _onScroll, child: page);

  Widget hide(Widget bar) => ValueListenableBuilder(
    valueListenable: this,
    builder: (context, shown, child) => IgnorePointer(
      ignoring: !shown,
      child: AnimatedSlide(
        offset: shown ? Offset.zero : const Offset(0, 1.6),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(opacity: shown ? 1 : 0, duration: const Duration(milliseconds: 180), child: child),
      ),
    ),
    child: bar,
  );
}

/// The main action of the welcome and sign-in pages: a wide gold bar with a soft shine and dark teal words.
class GoldButton extends StatelessWidget {
  const GoldButton({super.key, required this.label, required this.onPressed, this.busy = false});
  final String label;
  final VoidCallback? onPressed;

  /// Shows a spinner in place of the words while the action runs.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Opacity(
      opacity: onPressed == null && !busy ? .55 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: const LinearGradient(colors: [Color(0xFFD3A65A), Color(0xFFE2BD78), Color(0xFFF1D9A6)], stops: [0, .55, 1]),
          border: Border.all(color: const Color(0xFFF4E2BC), width: 1),
          boxShadow: const [BoxShadow(color: Color(0x4DA0762E), blurRadius: 16, offset: Offset(0, 7))],
        ),
        child: DecoratedBox(
          // A shine across the top half.
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white.withValues(alpha: .32), Colors.white.withValues(alpha: 0)],
              stops: const [0, .55],
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onPressed,
              child: SizedBox(
                height: 56,
                width: double.infinity,
                child: Center(
                  child: busy
                      ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: midnight))
                      : Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: midnight, fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: .1),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two or more choices as a pill: the chosen one filled in deep teal, as the board's Active / Past and Open / Finished.
class TabSwitch extends StatelessWidget {
  const TabSwitch({super.key, required this.labels, required this.selected, required this.onSelected});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    height: 46,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: hairline),
    ),
    child: Row(
      children: [
        for (final (i, label) in labels.indexed)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == selected,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: i == selected ? const LinearGradient(colors: [Color(0xFF0E4F58), midnight]) : null,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: i == selected ? Colors.white : ink, fontWeight: i == selected ? FontWeight.w700 : FontWeight.w600, fontSize: 14.5),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
