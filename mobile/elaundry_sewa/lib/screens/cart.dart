import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../photos.dart';
import '../state.dart';
import '../ui.dart';
import 'checkout.dart';

class CartView extends StatelessWidget {
  const CartView({super.key, required this.onPlaced, this.onFind});
  final void Function(Order) onPlaced;

  /// Opens the laundry search, from the empty cart.
  final VoidCallback? onFind;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) => Scaffold(
        backgroundColor: pageGrey,
        appBar: AppBar(title: const Text('Your cart'), backgroundColor: pageGrey),
        body: cart.lines.isEmpty
            ? EmptyCart(onFind: onFind)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Row(
                    children: [
                      const Icon(Icons.storefront_outlined, size: 18, color: deepTeal),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'From ${cart.catalog!.shop.name}',
                          style: const TextStyle(color: muted, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  CartLines(cart),
                  CartSummary(cart),
                ],
              ),
        bottomNavigationBar: cart.lines.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                    onPressed: () async {
                      final order = await Navigator.push<Order>(context, MaterialPageRoute(builder: (_) => const CheckoutScreen()));
                      if (order != null) onPlaced(order);
                    },
                    child: Text('Proceed to checkout   |   ${rupees(cart.total)}', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
      ),
    );
  }
}

/// The empty cart: a basket, a line on what to do, and the way to a laundry.
class EmptyCart extends StatelessWidget {
  const EmptyCart({super.key, this.onFind});
  final VoidCallback? onFind;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Photo(Photos.emptyBasket, size: 220),
          const SizedBox(height: 10),
          const Text(
            'Your cart is empty',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: ink, letterSpacing: -.4),
          ),
          const SizedBox(height: 8),
          const Text(
            'Add clothes, choose services, and schedule a pickup.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 15.5, height: 1.4),
          ),
          if (onFind != null) ...[
            const SizedBox(height: 26),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(240, 54)),
              onPressed: onFind,
              icon: const Icon(Icons.search_rounded),
              label: const Text('Find a laundry', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
            ),
          ],
        ],
      ),
    ),
  );
}

/// The editable items, grouped by category.
class CartLines extends StatelessWidget {
  const CartLines(this.cart, {super.key});
  final Cart cart;

  Future<void> _editNote(BuildContext context, CartLine line) async {
    final text = TextEditingController(text: line.note);
    final note = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Note for ${line.item.name}'),
        content: TextField(
          controller: text,
          autofocus: true,
          maxLength: 200,
          maxLines: 3,
          minLines: 1,
          decoration: const InputDecoration(hintText: 'For example: oil stain on the left sleeve'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, text.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (note != null) cart.setNote(line.item, note);
  }

  /// Shows the line's photo, or lets the customer take one, so the laundry's count can be checked against it.
  Future<void> _photo(BuildContext context, CartLine line) async {
    ListTile choice(BuildContext sheet, IconData icon, String text, Object value) =>
        ListTile(leading: Icon(icon), title: Text(text), onTap: () => Navigator.pop(sheet, value));
    final chosen = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (line.photo != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.file(
                    File(line.photo!),
                    height: 220,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Text('This photo is no longer on your phone.', style: TextStyle(color: muted)),
                  ),
                ),
              ),
            choice(sheet, Icons.photo_camera_outlined, line.photo == null ? 'Take a photo' : 'Take a new photo', ImageSource.camera),
            choice(sheet, Icons.photo_library_outlined, 'Choose from gallery', ImageSource.gallery),
            if (line.photo != null) choice(sheet, Icons.delete_outline_rounded, 'Remove photo', 'remove'),
          ],
        ),
      ),
    );
    if (chosen == null) return;
    if (chosen is! ImageSource) return cart.setPhoto(line.item, null);
    try {
      final file = await ImagePicker().pickImage(source: chosen, maxWidth: 1200, maxHeight: 1200, imageQuality: 80);
      if (file != null) cart.setPhoto(line.item, file.path);
    } on PlatformException {
      if (context.mounted) showMessage(context, 'Allow camera and photo access in your phone settings to add a photo.');
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 8),
      for (final line in cart.lines.values)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
          decoration: glassCard(radius: 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The customer's own photo when there is one, else the garment picture; tap to add or change it.
              Semantics(
                button: true,
                label: line.photo == null ? 'Add a photo of ${line.item.name}' : 'Photo of ${line.item.name}',
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _photo(context, line),
                  child: line.photo == null
                      ? Container(
                          width: 68,
                          height: 68,
                          decoration: creamTile(radius: 14),
                          alignment: Alignment.center,
                          child: ItemPhoto(line.item.name, size: 58),
                        )
                      : ItemPicture(item: line.item, photo: line.photo, size: 68),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.item.name,
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: ink),
                    ),
                    Text(line.item.service, style: const TextStyle(color: muted, fontSize: 13)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          rupees(line.item.price),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: ink),
                        ),
                        const Spacer(),
                        AddButton(
                          count: line.count,
                          onAdd: () => cart.setCount(line.item, 1),
                          onChanged: (n) => cart.setCount(line.item, n),
                          label: line.item.name,
                        ),
                      ],
                    ),
                    InkWell(
                      onTap: () => _editNote(context, line),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 2),
                        child: Text(
                          line.note.isEmpty ? '+ Add note' : 'Note: ${line.note}',
                          style: const TextStyle(color: deepTeal, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Remove ${line.item.name}',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_outline_rounded, color: muted, size: 22),
                    onPressed: () => cart.setCount(line.item, 0),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      rupees(line.total),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
    ],
  );
}

class CartSummary extends StatelessWidget {
  const CartSummary(this.cart, {super.key, this.discount = 0});
  final Cart cart;

  /// Rupees paid with coins.
  final int discount;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 4, bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: glassCard(radius: 18),
    child: Column(
      children: [
        AmountRow('Subtotal (${cart.pieces} ${cart.pieces == 1 ? 'item' : 'items'})', cart.subtotal),
        if (!cart.counter) AmountRow('Pickup and delivery', cart.deliveryFee),
        AmountRow('Platform fee', cart.catalog?.platformFee ?? 0),
        if (discount > 0) AmountRow('Paid with coins', -discount),
        const Divider(color: hairline),
        AmountRow('Total', cart.total - discount, bold: true),
      ],
    ),
  );
}
