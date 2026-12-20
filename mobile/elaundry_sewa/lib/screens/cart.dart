import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'checkout.dart';

class CartView extends StatelessWidget {
  const CartView({super.key, required this.onPlaced});
  final void Function(Order) onPlaced;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Your cart')),
        body: cart.lines.isEmpty
            ? const EmptyNote(icon: Icons.shopping_basket_outlined, title: 'Your cart is empty', detail: 'Choose a laundry on Home, then scan your clothes.')
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text('From ${cart.catalog!.shop.name}', style: const TextStyle(color: muted)),
                CartLines(cart),
                CartSummary(cart),
              ]),
        bottomNavigationBar: cart.lines.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: () async {
                    final order = await Navigator.push<Order>(context, MaterialPageRoute(builder: (_) => const CheckoutScreen()));
                    if (order != null) onPlaced(order);
                  },
                  child: const Text('Choose address and time'),
                ),
              ),
      ),
    );
  }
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
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (line.photo != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.file(File(line.photo!), height: 220, width: double.infinity, fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Text('This photo is no longer on your phone.', style: TextStyle(color: muted))),
              ),
            ),
          choice(sheet, Icons.photo_camera_outlined, line.photo == null ? 'Take a photo' : 'Take a new photo', ImageSource.camera),
          choice(sheet, Icons.photo_library_outlined, 'Choose from gallery', ImageSource.gallery),
          if (line.photo != null) choice(sheet, Icons.delete_outline_rounded, 'Remove photo', 'remove'),
        ]),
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
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final MapEntry(key: category, value: lines) in cart.byCategory.entries) ...[
                  SectionTitle(
                    category,
                    trailing: Text(
                      '${lines.fold(0, (n, l) => n + l.count)} pcs · ${rupees(lines.fold(0.0, (n, l) => n + l.total))}',
                      style: const TextStyle(color: brandTeal, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Card(
                    child: Column(children: [
                      for (final line in lines)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            ItemPicture(item: line.item, photo: line.photo, onTap: () => _photo(context, line)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(line.item.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                                Text('${rupees(line.item.price)} × ${line.count} = ${rupees(line.total)}', style: const TextStyle(color: muted)),
                                InkWell(
                                  onTap: () => _editNote(context, line),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    child: Text(
                                      line.note.isEmpty ? 'Add note' : 'Note: ${line.note}',
                                      style: const TextStyle(color: brandBlue, fontSize: 13, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ),
                              ]),
                            ),
                            CountStepper(count: line.count, onChanged: (n) => cart.setCount(line.item, n)),
                          ]),
                        ),
                    ]),
                  ),
                ],
      ]);
}

class CartSummary extends StatelessWidget {
  const CartSummary(this.cart, {super.key, this.discount = 0});
  final Cart cart;

  /// Rupees paid with coins.
  final int discount;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            AmountRow('${cart.pieces} pieces', cart.subtotal),
            if (!cart.counter) AmountRow('Pickup and delivery', cart.deliveryFee),
            AmountRow('Platform fee', cart.catalog?.platformFee ?? 0),
            if (discount > 0) AmountRow('Paid with coins', -discount),
            const Divider(),
            AmountRow('Total', cart.total - discount, bold: true),
          ]),
        ),
      );
}
