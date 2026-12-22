import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'art.dart';
import 'models.dart';

// The eLaundry Sewa palette, from brand/brand-sheet.png: midnight, ivory and gold.
const midnight = Color(0xFF0F1D36);
const ivory = Color(0xFFF8F4EC);
const champagne = Color(0xFFC6A15B);
const deepGold = Color(0xFF946C2B);

/// Buttons, links and selected things.
const brandBlue = midnight;

/// Icons and small accents.
const brandTeal = deepGold;

/// Highlights on dark backgrounds, such as coins.
const brandYellow = Color(0xFFE4C688);
const ink = midnight;
const muted = Color(0xFF5D6B7E);
const coinGold = deepGold;

/// The app's typeface, bundled in assets/fonts (SIL Open Font License).
const brandFont = 'PlusJakartaSans';

/// The light grey behind pages, and the hairlines between things.
const pageGrey = Color(0xFFF4F5F7);
const hairline = Color(0xFFEAECF0);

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
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: hairline)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: shape,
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
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: deepGold, textStyle: const TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w700))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFCFD5DE))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: midnight, width: 1.6)),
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
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: states.contains(WidgetState.selected) ? midnight : muted),
      ),
    ),
    chipTheme: const ChipThemeData(shape: StadiumBorder(side: BorderSide(color: hairline)), backgroundColor: Colors.white),
    snackBarTheme: const SnackBarThemeData(backgroundColor: midnight, contentTextStyle: TextStyle(fontFamily: brandFont, color: Colors.white)),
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
/// [wave] runs from 0 to 1 and shows that much of the gold wave, left to right, for the loader.
class BrandMarkPainter extends CustomPainter {
  const BrandMarkPainter({required this.colour, this.gold = champagne, this.wave = 1});
  final Color colour, gold;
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
      ..drawPath(lower, Paint()..color = gold)
      ..restore();
  }

  @override
  bool shouldRepaint(BrandMarkPainter old) => old.colour != colour || old.gold != gold || old.wave != wave;
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 48, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'eLaundry Sewa',
        image: true,
        child: CustomPaint(size: Size.square(size), painter: BrandMarkPainter(colour: onDark ? ivory : midnight)),
      );
}

/// The mark with its gold wave washing in and out: the app's own loading sign.
class BrandSpinner extends StatefulWidget {
  const BrandSpinner({super.key, this.size = 56, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  State<BrandSpinner> createState() => _BrandSpinnerState();
}

class _BrandSpinnerState extends State<BrandSpinner> with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: AnimatedBuilder(
          animation: _wave,
          builder: (context, _) => CustomPaint(
            size: Size.square(widget.size),
            painter: BrandMarkPainter(colour: widget.onDark ? ivory : midnight, wave: Curves.easeInOut.transform(_wave.value)),
          ),
        ),
      );
}

/// The full-screen loader while the app starts: midnight, the moving mark, the name and a line about the service.
class BrandLoader extends StatelessWidget {
  const BrandLoader({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: midnight,
        body: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(center: Alignment(0, -.2), radius: 1.1, colors: [Color(0xFF1C3157), midnight]),
          ),
          child: SafeArea(
            child: Column(children: [
              const Spacer(flex: 3),
              const Center(child: BrandSpinner(size: 120, onDark: true)),
              const SizedBox(height: 28),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 64),
                child: Image.asset('assets/logo-on-dark.png', height: 34, excludeFromSemantics: true),
              ),
              const SizedBox(height: 12),
              const Text('Doorstep laundry, done right', style: TextStyle(color: Color(0xCCF8F4EC), fontSize: 15, letterSpacing: .3)),
              const Spacer(flex: 4),
              Container(width: 36, height: 3, decoration: BoxDecoration(color: champagne, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 32),
            ]),
          ),
        ),
      );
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

/// A white card with a soft shadow and no border, for the calmer customer pages.
BoxDecoration softCard({double radius = 18}) => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(color: Color(0x0F0F1D36), blurRadius: 18, offset: Offset(0, 6)),
        BoxShadow(color: Color(0x0A0F1D36), blurRadius: 3, offset: Offset(0, 1)),
      ],
    );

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
        onTap: widget.onTap,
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
Future<String?> askText(BuildContext context, {required String title, String initial = '', int maxLength = 80}) {
  var text = initial;
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextFormField(initialValue: initial, autofocus: true, maxLength: maxLength, onChanged: (v) => text = v),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, text.trim()), child: const Text('Save')),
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
        child: path == null ? blank : Image.network('$apiBaseUrl/api/mobile/$path', fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => blank),
      ),
    );
  }
}

/// Runs an action once at a time, shows progress in the button and errors as a message.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.icon, this.tonal = false});
  final String label;
  final IconData? icon;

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
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: widget.tonal ? FilledButton.styleFrom(backgroundColor: brandTeal.withValues(alpha: .14), foregroundColor: brandBlue) : null,
        onPressed: _busy || widget.onPressed == null ? null : _run,
        child: _busy
            ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)],
                Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
              ]),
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
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 52, color: brandTeal),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: ink)),
          if (detail != null) ...[
            const SizedBox(height: 6),
            Text(detail!, textAlign: TextAlign.center, style: const TextStyle(color: muted)),
          ],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ]),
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
    if (items == null) return const Center(child: BrandSpinner(size: 52));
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
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 1; i <= 5; i++) Icon(i <= count ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: coinGold),
        ]),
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
    final blank = Container(color: brandTeal.withValues(alpha: .12), alignment: Alignment.center, child: Icon(icon, color: brandTeal, size: 36));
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
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: count == 1 ? 'Remove' : 'One less',
        icon: Icon(count == 1 ? Icons.delete_outline_rounded : Icons.remove_circle_outline_rounded),
        onPressed: () => onChanged(count - 1),
      ),
      SizedBox(width: 24, child: Text('$count', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
      IconButton(
        tooltip: 'One more',
        icon: const Icon(Icons.add_circle_outline_rounded),
        onPressed: count >= 99 ? null : () => onChanged(count + 1),
      ),
    ]);
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 12),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -.3, color: ink))),
          ?trailing,
        ]),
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
      child: Row(children: [Expanded(child: Text(label, style: style)), Text(rupees(amount), style: style)]),
    );
  }
}

class PremiumBadge extends StatelessWidget {
  const PremiumBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: brandYellow.withValues(alpha: .45), borderRadius: BorderRadius.circular(20)),
        child: const Text('Premium', style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final color = switch (order.status) { 'Completed' => const Color(0xFF1A8F4C), 'Cancelled' || 'PaymentFailed' => const Color(0xFFB3372F), 'Ready' || 'InDelivery' => const Color(0xFF2F6FDE), _ => deepGold };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(order.statusLabel, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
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
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 16, color: strong ? deepGold : muted),
            const SizedBox(width: 6),
            Expanded(child: Text(text, style: TextStyle(color: strong ? deepGold : ink, fontWeight: strong ? FontWeight.w700 : FontWeight.w500, fontSize: 13.5))),
          ]),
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
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(color: Color(0xFFF2F4F8), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Icon(iconFor(order), color: midnight, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(order.number, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink)),
                    Text([?subtitle, '${order.pieces} pieces'].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 13)),
                  ]),
                ),
                Text(rupees(order.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: ink)),
              ]),
              const SizedBox(height: 10),
              StatusPill(order),
              if (order.pickupText != null) fact(Icons.schedule_rounded, 'Pickup ${order.pickupNow ? order.pickupText!.toLowerCase() : order.pickupText}', strong: order.pickupNow && order.active),
              if (order.delivery != null) fact(Icons.local_shipping_outlined, '${order.atCounter ? 'Ready' : 'Delivery'} ${order.delivery!.label}'),
              if (footer != null) ...[const SizedBox(height: 12), footer!],
            ]),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${order.pieces} pieces', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 8),
          for (final i in order.items) ...[
            AmountRow('${i.count} × ${i.name}', i.price * i.count),
            if (i.note?.isNotEmpty ?? false)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('Note: ${i.note}', style: const TextStyle(color: brandTeal, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
          ],
          const Divider(height: 24),
          if (order.discount > 0) AmountRow('Paid with coins', -order.discount),
          AmountRow('Total (${order.payment.toLowerCase()})', order.amount, bold: true),
          if (order.preferences.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 4, children: [for (final p in order.preferences) Chip(label: Text(p), visualDensity: VisualDensity.compact)]),
          ],
          if (order.instructions != null) ...[
            const SizedBox(height: 12),
            const Text('Instructions', style: TextStyle(fontWeight: FontWeight.w700)),
            Text(order.instructions!),
          ],
          if (order.donatePieces > 0 || (order.donatedPieces ?? 0) > 0) ...[const SizedBox(height: 12), DonationNote(order)],
        ]),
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
      decoration: BoxDecoration(color: const Color(0xFFEFF8F2), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFB7E2C6))),
      child: Row(children: [
        const Icon(Icons.volunteer_activism_rounded, color: Color(0xFF1A8F4C), size: 22),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(color: Color(0xFF155F36), fontWeight: FontWeight.w600))),
      ]),
    );
  }
}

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
      child: ArtImage(Art.forItem(item.name), size: size * .64),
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

/// The tabs as a white pill floating above the bottom of the screen, with the chosen one highlighted.
class PillNavBar extends StatelessWidget {
  const PillNavBar({super.key, required this.items, required this.selected, required this.onSelected, this.background = pageGrey, this.dark = false});
  final List<PillNavItem> items;
  final int selected;
  final ValueChanged<int> onSelected;
  final Color background;

  /// A midnight pill with a gold icon for the selected tab, as on the vendor and admin apps.
  final bool dark;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: background,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Container(
        height: 64,
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 2),
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: hairline),
          boxShadow: const [BoxShadow(color: Color(0x1F0F1D36), blurRadius: 20, offset: Offset(0, 6))],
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
                    onTap: () => onSelected(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(color: i == selected ? (dark ? midnight : const Color(0xFFF6EEDC)) : Colors.transparent, borderRadius: BorderRadius.circular(28)),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Badge(
                            isLabelVisible: item.badge > 0,
                            backgroundColor: deepGold,
                            label: Text('${item.badge}'),
                            child: Icon(i == selected ? item.selectedIcon : item.icon, color: i == selected ? (dark ? champagne : deepGold) : muted, size: 24),
                          ),
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                item.label,
                                maxLines: 1,
                                style: TextStyle(fontSize: 11.5, color: i == selected ? (dark ? Colors.white : ink) : muted, fontWeight: i == selected ? (dark ? FontWeight.w600 : FontWeight.w800) : FontWeight.w500),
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
