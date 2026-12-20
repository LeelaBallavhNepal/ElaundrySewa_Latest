import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'models.dart';

const brandBlue = Color(0xFF0B4FA8);
const brandTeal = Color(0xFF0E94AA);
const brandYellow = Color(0xFFFFD166);
const ink = Color(0xFF17293D);
const muted = Color(0xFF52657A);
const coinGold = Color(0xFFB87700);

ThemeData appTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: brandBlue, primary: brandBlue, secondary: brandTeal, surface: Colors.white);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF3F7FB),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFF3F7FB),
      foregroundColor: ink,
      titleTextStyle: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFDFE8F1))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: shape,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52), shape: shape)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFC9D6E3))),
    ),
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
    if (items == null) return const Center(child: CircularProgressIndicator());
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
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink))),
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
    final color = switch (order.status) { 'Completed' => const Color(0xFF1B7F4B), 'Cancelled' || 'PaymentFailed' => const Color(0xFFB3372F), _ => brandBlue };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(20)),
      child: Text(order.statusLabel, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order, required this.onTap, this.footer, this.subtitle});
  final Order order;
  final VoidCallback? onTap;
  final Widget? footer;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(order.number, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
              Text(rupees(order.amount), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            ]),
            const SizedBox(height: 8),
            StatusPill(order),
            const SizedBox(height: 10),
            Text([?subtitle, '${order.pieces} pieces'].join(' · '), style: const TextStyle(color: ink)),
            if (order.pickupText != null) Text('Pickup ${order.pickupNow ? order.pickupText!.toLowerCase() : order.pickupText}', style: TextStyle(color: order.pickupNow && order.active ? brandTeal : muted, fontWeight: order.pickupNow && order.active ? FontWeight.w700 : null)),
            if (order.delivery != null) Text('${order.atCounter ? 'Ready' : 'Delivery'} ${order.delivery!.label}', style: const TextStyle(color: muted)),
            if (footer != null) ...[const SizedBox(height: 12), footer!],
          ]),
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
        ]),
      ),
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
    final placeholder = Container(
      width: size,
      height: size,
      color: brandTeal.withValues(alpha: .12),
      alignment: Alignment.center,
      child: Icon(iconFor(item), color: brandTeal, size: size * .5),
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
