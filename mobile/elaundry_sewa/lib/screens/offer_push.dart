import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';

/// Titles that read like quick-commerce pushes: short, playful, one emoji.
const pushTitleIdeas = ['Sparkle season ✨', 'Your wardrobe called 📞', 'Fresh deal, fresh clothes 🫧', 'Weekend wash party 🎉', 'Winter woollens, sorted 🧣'];

/// The admin writes an offer push, sees it as it will look on a phone, tests it, then sends it.
class OfferPushScreen extends StatefulWidget {
  const OfferPushScreen({super.key, this.offers = const []});

  /// Offers whose picture can go with the push.
  final List<Offer> offers;

  @override
  State<OfferPushScreen> createState() => _OfferPushScreenState();
}

class _OfferPushScreenState extends State<OfferPushScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(text: pushTitleIdeas.first);
  final _item = TextEditingController(text: 'Dry clean · Saree');
  final _price = TextEditingController(text: '249');
  final _old = TextEditingController(text: '399');
  String? _picture;
  Map<String, dynamic>? _audience;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _item, _price, _old]) {
      c.addListener(() => setState(() {}));
    }
    api.get('admin/push/audience').then((a) {
      if (mounted) setState(() => _audience = Map<String, dynamic>.from(a));
    }, onError: (_) {});
  }

  @override
  void dispose() {
    for (final c in [_title, _item, _price, _old]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _n(TextEditingController c) => double.tryParse(c.text.trim());

  Future<void> _send({required bool test}) async {
    if (!_form.currentState!.validate()) return;
    if (!test) {
      final n = _audience?['reachable'] ?? 0;
      final sure = await confirm(
        context,
        title: 'Send to $n customers?',
        text: 'Customers who turned offers off, or had an offer in the last 20 hours, are left out. This can\'t be taken back.',
        action: 'Send now',
      );
      if (!sure) return;
    }
    final r = await api.post('admin/push/offer', {
      'title': _title.text.trim(),
      'item': _item.text.trim(),
      'price': _n(_price),
      'oldPrice': _n(_old),
      'offerId': _picture,
      'test': test,
    });
    if (!mounted) return;
    showMessage(context, test ? 'Sent to your phone and your notifications.' : 'Sent to ${r['sent']} customers.');
    if (!test) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final pictures = [for (final o in widget.offers) if (o.picture != null) o];
    final price = _n(_price), old = _n(_old);
    final pushOn = _audience?['push'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Offer push')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('HOW IT LOOKS', style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          PushPreview(
            title: _title.text.trim().isEmpty ? 'Your title' : _title.text.trim(),
            item: _item.text.trim().isEmpty ? 'Service' : _item.text.trim(),
            price: price,
            oldPrice: old,
            picture: _picture == null ? null : pictures.where((o) => o.id == _picture).firstOrNull?.picture,
          ),
          const SizedBox(height: 18),
          TextFormField(
            controller: _title,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Title', helperText: 'Short and playful, with one emoji'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Write a title.' : null,
          ),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final idea in pushTitleIdeas)
              ActionChip(label: Text(idea, style: const TextStyle(fontSize: 12.5)), onPressed: () => _title.text = idea),
          ]),
          const SizedBox(height: 16),
          TextFormField(
            controller: _item,
            maxLength: 70,
            decoration: const InputDecoration(labelText: 'Service on offer', hintText: 'Dry clean · Saree', counterText: ''),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Name the service.' : null,
          ),
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Offer price', prefixText: '₹ '),
                validator: (v) => (double.tryParse(v ?? '') ?? 0) < 1 ? 'Enter the price.' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _old,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Old price (struck out)', prefixText: '₹ '),
                validator: (v) {
                  final o = double.tryParse(v ?? '');
                  return v!.trim().isNotEmpty && (o == null || o <= (price ?? 0)) ? 'More than the offer price.' : null;
                },
              ),
            ),
          ]),
          const SizedBox(height: 4),
          if (pictures.isNotEmpty) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              initialValue: _picture,
              decoration: const InputDecoration(labelText: 'Picture (optional)', helperText: 'Shows when the customer expands the notification'),
              items: [
                const DropdownMenuItem(value: null, child: Text('No picture')),
                for (final o in pictures) DropdownMenuItem(value: o.id, child: Text(o.title, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _picture = v),
            ),
          ],
          const SizedBox(height: 16),
          if (_audience != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(14)),
              child: Text(
                _audience!['reachable'] == 0
                    ? 'Every customer has had an offer in the last 20 hours, or turned offers off. You can still send a test to yourself.'
                    : pushOn
                    ? 'Reaches ${_audience!['reachable']} of ${_audience!['customers']} customers now. Each customer gets at most one offer a day, and only if offers are on.'
                    : 'Goes to the notification centre of ${_audience!['reachable']} customers. Phone pushes start once Firebase is set up on the server.',
                style: const TextStyle(color: ink, fontSize: 13),
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton.icon(onPressed: () => _send(test: true), icon: const Icon(Icons.phone_iphone_rounded), label: const Text('Send a test to me')),
          const SizedBox(height: 10),
          BusyButton(label: 'Send to customers', onPressed: () => _send(test: false)),
        ]),
      ),
    );
  }
}

/// A phone lock-screen notification, as quick-commerce apps send them: app icon, bold title, the deal with the old price struck.
class PushPreview extends StatelessWidget {
  const PushPreview({super.key, required this.title, required this.item, this.price, this.oldPrice, this.picture});
  final String title, item;
  final double? price, oldPrice;
  final String? picture;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF223A5E), Color(0xFF15253F)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x22FFFFFF))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 42,
                height: 42,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: midnight, borderRadius: BorderRadius.circular(10), border: Border.all(color: champagne.withValues(alpha: .6))),
                child: const BrandMark(size: 30, onDark: true),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: 'Get $item @ ${price == null ? '₹—' : rupees(price!)}'),
                      if (oldPrice != null && price != null && oldPrice! > price!) ...[
                        const TextSpan(text: ' '),
                        TextSpan(text: rupees(oldPrice!), style: const TextStyle(decoration: TextDecoration.lineThrough, decorationColor: Colors.white)),
                      ],
                    ]),
                    style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 14, height: 1.3),
                  ),
                ]),
              ),
              const Text('now', style: TextStyle(color: Color(0x99FFFFFF), fontSize: 12.5)),
            ]),
            if (picture != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(aspectRatio: 2, child: Image.network('$apiBaseUrl/api/mobile/$picture', fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())),
              ),
            ],
          ]),
        ),
      );
}
