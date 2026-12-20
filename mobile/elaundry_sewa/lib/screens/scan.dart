import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'tags.dart';

/// An editable row of the scan result. Nothing reaches the cart until the customer confirms it.
class _Found {
  _Found(this.item, this.count, {this.unsure = false, this.seen = '', this.photo});
  CatalogItem item;
  int count;
  bool unsure;
  final String seen;

  /// The photo the item was found in. It goes with the item into the cart.
  final String? photo;
  bool get fromPhoto => photo != null;
}

/// Adds what it finds to [cart]. Pops true when the customer wants to go to the cart.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.cart, required this.service, this.byTag = false});
  final Cart cart;
  final String service;

  /// Opens the tag scanner straight away instead of waiting for a photo.
  final bool byTag;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  late final cart = widget.cart;
  String? _photo, _error;
  bool _busy = false, _demo = false;
  List<_Found> _found = [];
  List<String> _unmatched = [];

  /// A tag is one piece, so it counts once even if it is scanned again.
  final _tags = <String>{};

  @override
  void initState() {
    super.initState();
    if (widget.byTag) WidgetsBinding.instance.addPostFrameCallback((_) => _scanTags());
  }

  Future<void> _scanTags() => Navigator.push(context, MaterialPageRoute(builder: (_) => AddByTagScreen(onCode: _addTag)));

  Future<String> _addTag(String code) async {
    if (_tags.contains(code)) return 'This piece is already added';
    final catalog = cart.catalog!;
    final tag = await api.get('scan/tag/$code?shop=${catalog.shop.id}');
    final item = catalog.byId[tag['priceId']];
    if (item == null) throw ApiException("${tag['name']} isn't on this laundry's price list. Add it by hand.");
    if (!mounted) return '';
    setState(() {
      _tags.add(code);
      _error = null;
      _put(item, unsure: tag['unsure']);
    });
    return '${item.name} added, ${rupees(item.price)}';
  }

  void _put(CatalogItem item, {bool unsure = false}) {
    final same = _found.where((f) => f.item.id == item.id).firstOrNull;
    same == null ? _found.add(_Found(item, 1, unsure: unsure)) : same.count++;
  }

  Future<void> _scan(ImageSource source) async {
    final XFile? file;
    try {
      // Large enough to tell fabrics apart, small enough for a mobile connection.
      file = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
    } on PlatformException {
      if (mounted) showMessage(context, 'Allow camera and photo access in your phone settings to scan.');
      return;
    }
    if (file == null || !mounted) return;
    setState(() {
      _photo = file!.path;
      _busy = true;
      _error = null;
      // Unchecked items from an earlier photo are replaced, so a retake can't count them twice.
      _found = [for (final f in _found) if (!f.fromPhoto) f];
      _unmatched = [];
    });
    try {
      final catalog = cart.catalog!;
      final path = file.path;
      final result = await api.scan(path, shopId: catalog.shop.id, service: widget.service);
      if (!mounted) return;
      setState(() {
        _demo = result.demo;
        _unmatched = result.unmatched;
        _found = [
          ..._found,
          for (final i in result.items)
            if (catalog.byId[i.priceId] case final item?) _Found(item, i.count, unsure: i.unsure, seen: i.seen, photo: path),
        ];
        if (_found.isEmpty && _unmatched.isEmpty) _error = 'No clothes found. Try again in good light with the clothes spread out.';
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addByHand({String? replaces}) async {
    final item = await pickCatalogItem(context, cart: cart, service: widget.service);
    if (item == null || !mounted) return;
    setState(() {
      _unmatched = [for (final u in _unmatched) if (u != replaces) u];
      _put(item);
    });
  }

  Future<void> _change(_Found found) async {
    final item = await pickCatalogItem(context, cart: cart, service: widget.service);
    if (item == null || !mounted) return;
    setState(() {
      found
        ..item = item
        ..unsure = false;
    });
  }

  void _addToCart({required bool openCart}) {
    final pieces = _found.fold(0, (n, f) => n + f.count);
    for (final f in _found) {
      cart.add(f.item, f.count, photo: f.photo);
    }
    if (openCart) {
      Navigator.pop(context, true);
      return;
    }
    showMessage(context, '$pieces added. ${cart.pieces} pieces in your cart.');
    setState(() {
      _photo = null;
      _found = [];
      _unmatched = [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = _found.fold(0.0, (n, f) => n + f.item.price * f.count);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.service),
        actions: [
          ListenableBuilder(
            listenable: cart,
            builder: (context, _) => IconButton(
              tooltip: 'Open cart',
              onPressed: () => Navigator.pop(context, true),
              icon: Badge(isLabelVisible: cart.pieces > 0, label: Text('${cart.pieces}'), child: const Icon(Icons.shopping_basket_outlined)),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: _photo == null
              ? Container(
                  padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 24),
                  color: brandTeal.withValues(alpha: .1),
                  child: const Column(children: [
                    Icon(Icons.checkroom_rounded, size: 64, color: brandTeal),
                    SizedBox(height: 12),
                    Text(
                      'Take or choose a photo: spread the clothes out on a plain surface, in good light.\n\nScan tag: for clothes that still have a QR tag from an earlier order.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: ink),
                    ),
                  ]),
                )
              : Stack(alignment: Alignment.center, children: [
                  Image.file(File(_photo!), height: 220, width: double.infinity, fit: BoxFit.cover),
                  if (_busy)
                    Container(
                      height: 220,
                      color: Colors.black54,
                      alignment: Alignment.center,
                      child: const Column(mainAxisSize: MainAxisSize.min, children: [
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 12),
                        Text('Recognising your clothes…', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                ]),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _scan(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_rounded),
              label: const Text('Camera'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _scan(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Gallery'),
            ),
          ),
        ]),
        Wrap(alignment: WrapAlignment.center, children: [
          TextButton.icon(onPressed: _busy ? null : _scanTags, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('Scan tag')),
          TextButton.icon(onPressed: _busy ? null : _addByHand, icon: const Icon(Icons.playlist_add_rounded), label: const Text('Add by hand')),
        ]),
        if (_error != null) _Notice(icon: Icons.info_outline_rounded, text: _error!),
        if (_demo && _found.any((f) => f.fromPhoto))
          const _Notice(icon: Icons.science_outlined, text: 'Demo mode: these are sample items, not read from your photo.'),
        if (_found.isNotEmpty) const SectionTitle('Check your items'),
        for (final f in _found)
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
              child: Row(children: [
                ItemPicture(item: f.item, photo: f.photo),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(f.item.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text('${f.item.category} · ${rupees(f.item.price)} each', style: const TextStyle(color: muted)),
                    if (f.seen.isNotEmpty && !_demo) Text(f.seen, style: const TextStyle(color: muted, fontSize: 12)),
                    InkWell(
                      onTap: () => _change(f),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          f.unsure ? 'Not sure about this one. Tap to change' : 'Change item',
                          style: TextStyle(color: f.unsure ? const Color(0xFFA85B00) : brandBlue, fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                    ),
                  ]),
                ),
                CountStepper(
                  count: f.count,
                  onChanged: (n) => setState(() => n == 0 ? _found.remove(f) : f.count = n),
                ),
              ]),
            ),
          ),
        for (final u in _unmatched)
          Card(
            child: ListTile(
              title: Text(u),
              subtitle: const Text('Not on the price list. Choose the closest item.'),
              trailing: TextButton(onPressed: () => _addByHand(replaces: u), child: const Text('Choose')),
            ),
          ),
      ]),
      bottomNavigationBar: _found.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Expanded(child: OutlinedButton(onPressed: () => _addToCart(openCart: false), child: const Text('Add & scan more', textAlign: TextAlign.center))),
                  const SizedBox(width: 10),
                  Expanded(child: FilledButton(onPressed: () => _addToCart(openCart: true), child: Text('Add ${rupees(total)}'))),
                ]),
              ),
            ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: brandYellow.withValues(alpha: .3), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [Icon(icon, color: ink), const SizedBox(width: 10), Expanded(child: Text(text, style: const TextStyle(color: ink)))]),
      );
}

/// Searchable price list for one service.
Future<CatalogItem?> pickCatalogItem(BuildContext context, {required Cart cart, required String service}) {
  final catalog = cart.catalog!;
  var query = '';
  return showModalBottomSheet<CatalogItem>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(builder: (context, setSheet) {
      final items = [for (final i in catalog.items) if (i.service == service && i.name.toLowerCase().contains(query.toLowerCase())) i];
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .7,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Search clothes', prefixIcon: Icon(Icons.search_rounded)),
                onChanged: (v) => setSheet(() => query = v.trim()),
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? const EmptyNote(icon: Icons.search_off_rounded, title: 'Nothing matches')
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(items[i].name),
                        subtitle: Text(items[i].category),
                        trailing: Text(rupees(items[i].price), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        onTap: () => Navigator.pop(context, items[i]),
                      ),
                    ),
            ),
          ]),
        ),
      );
    }),
  );
}
