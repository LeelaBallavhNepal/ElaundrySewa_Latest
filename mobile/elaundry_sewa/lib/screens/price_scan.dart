import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'admin.dart' show plain, readNumber;

/// One item read from the photo, as the laundry checks it before saving.
class PriceRow {
  PriceRow({required String name, required String category, double? price, this.unsure = false, this.matchId, this.currentPrice, this.include = true})
      : name = TextEditingController(text: name),
        category = TextEditingController(text: category),
        price = TextEditingController(text: price == null ? '' : plain(price));

  PriceRow.fromJson(Json j)
      : this(
          name: j['name'],
          category: j['currentCategory'] ?? j['category'],
          price: (j['price'] as num?)?.toDouble(),
          unsure: j['confidence'] != 'high',
          matchId: j['matchId'],
          currentPrice: (j['currentPrice'] as num?)?.toDouble(),
          // A line with no price stays out until the laundry types one.
          include: j['price'] != null,
        );

  final TextEditingController name, category, price;
  final bool unsure;

  /// The item already on the shop's list that this line would change.
  final String? matchId;
  final double? currentPrice;
  bool include;

  double? get value => readNumber(price.text, 100000);

  void dispose() {
    name.dispose();
    category.dispose();
    price.dispose();
  }
}

/// Builds or updates the price list from a photo of a price board, a printed list or the clothes themselves.
/// Nothing is saved until the laundry checks the lines. Pops the saved shop.
class PriceScanScreen extends StatefulWidget {
  const PriceScanScreen({super.key, required this.shop, this.service, this.rows, this.send});
  final MyShop shop;
  final String? service;

  /// Lines already read, for tests.
  @visibleForTesting
  final List<PriceRow>? rows;

  /// Saves the checked lines. Defaults to the server.
  final Future<dynamic> Function(Json body)? send;

  @override
  State<PriceScanScreen> createState() => _PriceScanScreenState();
}

class _PriceScanScreenState extends State<PriceScanScreen> {
  final _form = GlobalKey<FormState>();
  late final _service = TextEditingController(text: widget.service ?? widget.shop.services.firstOrNull ?? 'Wash & clean');
  late List<PriceRow> _rows = widget.rows ?? [];
  bool _busy = false, _demo = false;
  String? _error;

  @override
  void dispose() {
    _service.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _scan(ImageSource source) async {
    final service = _service.text.trim();
    if (service.isEmpty) return setState(() => _error = 'Choose a service first.');
    final XFile? file;
    try {
      // Large enough to read small print on a price board.
      file = await ImagePicker().pickImage(source: source, maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
    } on PlatformException {
      if (mounted) showMessage(context, 'Allow camera and photo access in your phone settings to read a price list.');
      return;
    }
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await api.scanPrices(file.path, service: service);
      if (!mounted) return;
      setState(() {
        for (final r in _rows) {
          r.dispose();
        }
        _demo = data['demo'] ?? false;
        _rows = [for (final j in data['items']) PriceRow.fromJson(j)];
        if (_rows.isEmpty) _error = 'No items or prices found. Try again closer, in good light.';
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final chosen = _rows.where((r) => r.include).toList();
    final body = {
      'service': _service.text.trim(),
      'items': [
        for (final r in chosen) {'name': r.name.text.trim(), 'category': r.category.text.trim(), 'price': r.value},
      ],
    };
    final saved = await (widget.send ?? (b) => api.post('shop/items/bulk', b))(body);
    if (mounted) Navigator.pop(context, saved);
  }

  String? _required(String? v) => v!.trim().isEmpty ? 'Required' : null;

  Widget _row(PriceRow r) {
    final value = r.value;
    final change = r.matchId == null
        ? 'New item'
        : value == null || value == r.currentPrice
            ? 'Already on your list at ${rupees(r.currentPrice ?? 0)}'
            : 'Changes your price from ${rupees(r.currentPrice ?? 0)} to ${rupees(value)}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Checkbox(value: r.include, onChanged: (v) => setState(() => r.include = v!)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: r.name,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Item', counterText: '', isDense: true),
                    validator: (v) => r.include ? _required(v) : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: r.price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Price', prefixText: '₹ ', isDense: true),
                    onChanged: (_) => setState(() => r.include = r.include || r.value != null),
                    validator: (v) => !r.include || (readNumber(v!, 100000) ?? 0) >= 1 ? null : '1 to 100000',
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              TextFormField(
                controller: r.category,
                maxLength: 40,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Category', counterText: '', isDense: true),
                validator: (v) => r.include ? _required(v) : null,
              ),
              const SizedBox(height: 6),
              Text(change, style: const TextStyle(color: muted, fontSize: 12)),
              if (r.unsure) const Text('Hard to read. Please check this one.', style: TextStyle(color: Color(0xFFA85B00), fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = _rows.where((r) => r.include).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Prices from a photo')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
            'Take a photo of your price board or list, or of the clothes you clean. We read the items and prices, and you check them before anything is saved.',
            style: TextStyle(color: ink),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _service,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Service for these prices'),
            onChanged: (_) => setState(() {}),
          ),
          Wrap(spacing: 8, children: [
            for (final s in widget.shop.services)
              ChoiceChip(label: Text(s), selected: _service.text.trim() == s, onSelected: (_) => setState(() => _service.text = s)),
          ]),
          const SizedBox(height: 12),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Column(children: [CircularProgressIndicator(), SizedBox(height: 12), Text('Reading your photo…')]),
            )
          else
            Row(children: [
              Expanded(
                child: FilledButton.icon(onPressed: () => _scan(ImageSource.camera), icon: const Icon(Icons.photo_camera_rounded), label: const Text('Camera')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                    onPressed: () => _scan(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('Gallery')),
              ),
            ]),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: ink))),
          if (_demo) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Demo mode: these are sample items, not read from your photo.')),
          if (_rows.isNotEmpty) SectionTitle('Check ${_rows.length} ${_rows.length == 1 ? 'item' : 'items'}'),
          for (final r in _rows) _row(r),
        ]),
      ),
      bottomNavigationBar: count == 0
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: BusyButton(label: 'Save $count ${count == 1 ? 'price' : 'prices'}', onPressed: _save),
              ),
            ),
    );
  }
}
