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
                  if (cart.needPhotos.isNotEmpty) const PhotosNeededNote(),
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
                      // The clothes need a photo first: one photo of them all, or the one item still missing its own.
                      final missing = cart.needPhotos;
                      if (missing.length == 1) return addLinePhoto(context, missing.single);
                      if (missing.isNotEmpty) return addPhotoForAll(context, missing);
                      final order = await Navigator.push<Order>(context, MaterialPageRoute(builder: (_) => const CheckoutScreen()));
                      if (order != null) onPlaced(order);
                    },
                    child: Text(
                      cart.needPhotos.isEmpty ? 'Proceed to checkout   |   ${rupees(cart.total)}' : 'Add a photo to continue',
                      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Why the cart asks for photos, above the items while some still need one.
class PhotosNeededNote extends StatelessWidget {
  const PhotosNeededNote({super.key});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF6E0),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0x66C9913A)),
    ),
    child: const Row(
      children: [
        Icon(Icons.add_a_photo_rounded, color: deepGold),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'Lay out your clothes and take one photo of them all, or tap an item to add its own. '
            'It stays with your order as proof of what you handed over, for you and the laundry.',
            style: TextStyle(color: ink, fontSize: 13.5, height: 1.35),
          ),
        ),
      ],
    ),
  );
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

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 8),
      for (final line in cart.lines.values) _CartLine(cart, line, onNote: () => _editNote(context, line)),
    ],
  );
}

/// Shows a cart line's photo, or lets the customer take one. It is kept with the order, so the laundry's count and
/// the clothes' state can be checked against it.
Future<void> addLinePhoto(BuildContext context, CartLine line, {Cart? into}) async {
  final target = into ?? cart;
  final path = await _photoFor(
    context,
    title: 'Photo of ${line.item.name} (${line.count})',
    text: 'Lay the pieces out together. We keep the photo with your order, so you and the laundry can check what was handed over.',
    current: line.photo,
  );
  if (path != null) target.setPhoto(line.item, path.isEmpty ? null : path);
}

/// One photo of all the clothes still missing one, so the customer doesn't take a photo per item.
Future<void> addPhotoForAll(BuildContext context, List<CartLine> lines, {Cart? into}) async {
  final target = into ?? cart;
  final pieces = lines.fold(0, (n, l) => n + l.count);
  final path = await _photoFor(
    context,
    title: 'Photo of your clothes',
    text:
        'Lay out all $pieces pieces together and take one photo. We keep it with your order, so you and the laundry can check '
        'what was handed over. To add a photo for one item instead, tap that item.',
  );
  if (path == null || path.isEmpty) return;
  for (final l in lines) {
    target.setPhoto(l.item, path);
  }
}

/// Asks for a photo from the camera or gallery. Null when nothing changed, empty when [current] is removed.
Future<String?> _photoFor(BuildContext context, {required String title, required String text, String? current}) async {
  ListTile choice(BuildContext sheet, IconData icon, String text, Object value) =>
      ListTile(leading: Icon(icon), title: Text(text), onTap: () => Navigator.pop(sheet, value));
  final chosen = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink),
                ),
                const SizedBox(height: 4),
                Text(text, style: const TextStyle(color: muted, height: 1.35)),
              ],
            ),
          ),
          if (current != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.file(
                  File(current),
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Text('This photo is no longer on your phone.', style: TextStyle(color: muted)),
                ),
              ),
            ),
          choice(sheet, Icons.photo_camera_outlined, current == null ? 'Take a photo' : 'Take a new photo', ImageSource.camera),
          choice(sheet, Icons.photo_library_outlined, 'Choose from gallery', ImageSource.gallery),
          if (current != null) choice(sheet, Icons.delete_outline_rounded, 'Remove photo', 'remove'),
        ],
      ),
    ),
  );
  if (chosen == null) return null;
  if (chosen is! ImageSource) return '';
  try {
    final file = await ImagePicker().pickImage(source: chosen, maxWidth: 1200, maxHeight: 1200, imageQuality: 80);
    return file?.path;
  } on PlatformException {
    if (context.mounted) showMessage(context, 'Allow camera and photo access in your phone settings to add a photo.');
    return null;
  }
}

/// One cart line: the customer's photo (or the piece's picture with a camera while it has none), name, price, count and note.
class _CartLine extends StatelessWidget {
  const _CartLine(this.cart, this.line, {required this.onNote});
  final Cart cart;
  final CartLine line;
  final VoidCallback onNote;

  @override
  Widget build(BuildContext context) {
    final needed = !cart.counter && line.photo == null;
    return Container(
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
              onTap: () => addLinePhoto(context, line, into: cart),
              child: line.photo == null
                  ? Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          decoration: needed ? creamTile(radius: 14).copyWith(border: Border.all(color: deepGold, width: 1.6)) : creamTile(radius: 14),
                          alignment: Alignment.center,
                          child: ItemPhoto(line.item.name, size: 58),
                        ),
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: needed ? deepGold : deepTeal,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.add_a_photo_rounded, size: 13, color: Colors.white),
                          ),
                        ),
                      ],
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
                if (needed)
                  InkWell(
                    onTap: () => addLinePhoto(context, line, into: cart),
                    child: const Padding(
                      padding: EdgeInsets.only(top: 3),
                      child: Text(
                        'Photo needed: tap to add',
                        style: TextStyle(color: deepGold, fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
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
                  onTap: onNote,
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
    );
  }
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
