import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../art.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'cart_bar.dart';
import 'tags.dart';

/// An editable row of the clothes being added. Nothing reaches the cart until the customer confirms it.
class _Found {
  _Found(this.item, this.count, {this.unsure = false, this.seen = '', this.photo, this.scanned = false});
  CatalogItem item;
  int count;
  bool unsure;
  final String seen;

  /// A photo of the piece: the scanned photo it was found in, or one the customer added. It goes with the item into the cart.
  String? photo;

  /// Found in a scanned photo, so a new scan replaces it rather than counting it twice.
  final bool scanned;
}

/// Lets the customer add clothes three ways: scan them with the camera, upload a photo from the gallery,
/// or enter them by hand from the price list. Adds what they confirm to [cart].
/// Pops true when the customer wants to go to the cart.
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

  Future<XFile?> _pick(ImageSource source) async {
    try {
      // Large enough to tell fabrics apart, small enough for a mobile connection.
      return await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
    } on PlatformException {
      if (mounted) showMessage(context, 'Allow camera and photo access in your phone settings to add photos.');
      return null;
    }
  }

  Future<void> _scan(ImageSource source) async {
    final file = await _pick(source);
    if (file == null || !mounted) return;
    setState(() {
      _photo = file.path;
      _busy = true;
      _error = null;
      // Unchecked items from an earlier photo are replaced, so a retake can't count them twice.
      _found = [
        for (final f in _found)
          if (!f.scanned) f,
      ];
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
            if (catalog.byId[i.priceId] case final item?) _Found(item, i.count, unsure: i.unsure, seen: i.seen, photo: path, scanned: true),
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
      _unmatched = [
        for (final u in _unmatched)
          if (u != replaces) u,
      ];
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

  /// A photo of one piece, so the laundry can check what it receives.
  Future<void> _itemPhoto(_Found found) async {
    final chosen = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(sheet, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(sheet, ImageSource.gallery),
            ),
            if (found.photo != null && !found.scanned)
              ListTile(leading: const Icon(Icons.delete_outline_rounded), title: const Text('Remove photo'), onTap: () => Navigator.pop(sheet, 'remove')),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    if (chosen is! ImageSource) return setState(() => found.photo = null);
    final file = await _pick(chosen);
    if (file != null && mounted) setState(() => found.photo = file.path);
  }

  /// Adds the checked items and stays here, so more can be added; "View cart" below goes to the cart.
  void _addToCart() {
    final pieces = _found.fold(0, (n, f) => n + f.count);
    for (final f in _found) {
      cart.add(f.item, f.count, photo: f.photo);
    }
    HapticFeedback.lightImpact();
    showMessage(context, '$pieces ${pieces == 1 ? 'piece' : 'pieces'} added to your cart.');
    setState(() {
      _photo = null;
      _found = [];
      _unmatched = [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final pieces = _found.fold(0, (n, f) => n + f.count);
    final total = _found.fold(0.0, (n, f) => n + f.item.price * f.count);
    final started = _photo != null || _found.isNotEmpty || _unmatched.isNotEmpty;
    return Scaffold(
      backgroundColor: pageGrey,
      appBar: AppBar(
        // Two lines in the bar: a little taller, and shrunk to fit on phones with large text.
        toolbarHeight: 64,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Add clothes'),
              Text(
                '${widget.service} · ${cart.catalog?.shop.name ?? ''}',
                style: const TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
        actions: [
          ListenableBuilder(
            listenable: cart,
            builder: (context, _) => IconButton(
              tooltip: 'Open cart',
              onPressed: () => Navigator.pop(context, true),
              icon: Badge(
                isLabelVisible: cart.pieces > 0,
                backgroundColor: deepGold,
                label: Text('${cart.pieces}'),
                child: const Icon(Icons.shopping_bag_outlined),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          if (!started) ...[
            const SizedBox(height: 8),
            const Text(
              'How would you like to add your clothes?',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink, letterSpacing: -.4, height: 1.2),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose one. You can mix them, and check every item before it goes in your cart.',
              style: TextStyle(color: muted, fontSize: 14, height: 1.4),
            ),
            const SizedBox(height: 22),
            _Way(
              icon: Icons.photo_camera_outlined,
              title: 'Scan with camera',
              text: 'Spread the clothes on a plain surface. We find each piece.',
              primary: true,
              onTap: () => _scan(ImageSource.camera),
            ),
            _Way(
              icon: Icons.photo_library_outlined,
              title: 'Upload from gallery',
              text: 'Choose a photo of your clothes you already took.',
              onTap: () => _scan(ImageSource.gallery),
            ),
            _Way(
              icon: Icons.edit_note_rounded,
              title: 'Enter manually',
              text: 'Pick each piece from the price list. Add its photo if you like.',
              onTap: _addByHand,
            ),
            const SizedBox(height: 6),
            Center(
              child: TextButton.icon(
                onPressed: _scanTags,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                label: const Text('Clothes have a QR tag? Scan the tag'),
              ),
            ),
            const SizedBox(height: 18),
            const _Tips(),
          ] else ...[
            Row(
              children: [
                _MiniWay(icon: Icons.photo_camera_outlined, label: 'Camera', onTap: _busy ? null : () => _scan(ImageSource.camera)),
                _MiniWay(icon: Icons.photo_library_outlined, label: 'Gallery', onTap: _busy ? null : () => _scan(ImageSource.gallery)),
                _MiniWay(icon: Icons.edit_note_rounded, label: 'Manually', onTap: _busy ? null : _addByHand),
                _MiniWay(icon: Icons.qr_code_scanner_rounded, label: 'Tag', onTap: _busy ? null : _scanTags),
              ],
            ),
            const SizedBox(height: 18),
            if (_photo != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Image.file(File(_photo!), height: 200, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(height: 200)),
                    if (_busy)
                      Container(
                        height: 200,
                        color: const Color(0xB30B3C42),
                        alignment: Alignment.center,
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            BrandSpinner(size: 44),
                            SizedBox(height: 12),
                            Text(
                              'Finding your clothes…',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            if (_error != null) _Note(icon: Icons.info_outline_rounded, text: _error!),
            if (_demo && _found.any((f) => f.scanned))
              const _Note(icon: Icons.science_outlined, text: 'Demo mode: these are sample items, not read from your photo.'),
            if (_found.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'YOUR ITEMS',
                      style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.6),
                    ),
                  ),
                  Text(
                    '$pieces ${pieces == 1 ? 'piece' : 'pieces'}',
                    style: const TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            for (final f in _found)
              _ItemRow(
                found: f,
                demo: _demo,
                onChange: () => _change(f),
                onPhoto: () => _itemPhoto(f),
                onCount: (n) => setState(() => n == 0 ? _found.remove(f) : f.count = n),
              ),
            for (final u in _unmatched)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                decoration: softCard(),
                child: Row(
                  children: [
                    const Icon(Icons.help_outline_rounded, color: deepGold),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            u,
                            style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
                          ),
                          const Text('Not on the price list. Choose the closest item.', style: TextStyle(color: muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => _addByHand(replaces: u),
                      child: const Text('Choose'),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
      bottomNavigationBar: _found.isEmpty
          // Once something is in the cart, the live cart pill shows here; tapping it goes to the cart.
          ? CartBarSlot(cart: cart, onTap: () => Navigator.pop(context, true))
          : DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Color(0x140B3C42), blurRadius: 16, offset: Offset(0, -4))],
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rupees(total),
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ink),
                            ),
                            Text('$pieces ${pieces == 1 ? 'piece' : 'pieces'}', style: const TextStyle(color: muted, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      FilledButton(
                        onPressed: _addToCart,
                        style: FilledButton.styleFrom(
                          backgroundColor: midnight,
                          foregroundColor: Colors.white,
                          backgroundBuilder: plainButtonBackground,
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                        ),
                        child: const Text('Add to cart'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// One of the three ways to add clothes, as a large card.
class _Way extends StatelessWidget {
  const _Way({required this.icon, required this.title, required this.text, required this.onTap, this.primary = false});
  final IconData icon;
  final String title, text;
  final VoidCallback onTap;

  /// The camera card is dark, so the quickest way stands out.
  final bool primary;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: primary
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0B3C42), Color(0xFF13565C)]),
                boxShadow: const [BoxShadow(color: Color(0x330B3C42), blurRadius: 18, offset: Offset(0, 8))],
              )
            : softCard(),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: primary ? const Color(0x1FFFFFFF) : const Color(0xFFF2F4F8), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Icon(icon, color: primary ? champagne : midnight, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: primary ? Colors.white : ink),
                  ),
                  const SizedBox(height: 3),
                  Text(text, style: TextStyle(fontSize: 13, height: 1.35, color: primary ? const Color(0xB3FFFFFF) : muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: primary ? const Color(0x80FFFFFF) : muted),
          ],
        ),
      ),
    ),
  );
}

/// A small way to add more once some clothes are in.
class _MiniWay extends StatelessWidget {
  const _MiniWay({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Opacity(
      opacity: onTap == null ? .4 : 1,
      child: Pressable(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: hairline),
                boxShadow: const [BoxShadow(color: Color(0x140B3C42), blurRadius: 12, offset: Offset(0, 4))],
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: midnight, size: 23),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One piece being added: its photo or a picture of its kind, the price and how many.
class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.found, required this.demo, required this.onChange, required this.onPhoto, required this.onCount});
  final _Found found;
  final bool demo;
  final VoidCallback onChange, onPhoto;
  final ValueChanged<int> onCount;

  @override
  Widget build(BuildContext context) {
    final f = found;
    Widget link(IconData icon, String text, VoidCallback onTap, {Color color = deepGold}) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 3),
            Text(
              text,
              style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ],
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 0, 8),
      decoration: softCard(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ItemPicture(item: f.item, photo: f.photo, size: 60, onTap: f.scanned ? null : onPhoto),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f.item.name,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: ink),
                ),
                Text('${rupees(f.item.price)} each · ${f.item.category}', style: const TextStyle(color: muted, fontSize: 13)),
                if (f.seen.isNotEmpty && !demo) Text(f.seen, style: const TextStyle(color: muted, fontSize: 12)),
                Wrap(
                  spacing: 10,
                  children: [
                    link(
                      f.unsure ? Icons.help_outline_rounded : Icons.swap_horiz_rounded,
                      f.unsure ? 'Not sure. Change' : 'Change',
                      onChange,
                      color: f.unsure ? const Color(0xFFA85B00) : deepGold,
                    ),
                    if (!f.scanned) link(Icons.add_a_photo_outlined, f.photo == null ? 'Add photo' : 'Change photo', onPhoto),
                  ],
                ),
              ],
            ),
          ),
          CountStepper(count: f.count, onChanged: onCount),
        ],
      ),
    );
  }
}

/// How to get a good scan.
class _Tips extends StatelessWidget {
  const _Tips();

  @override
  Widget build(BuildContext context) {
    Widget tip(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: deepGold),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(color: ink, fontSize: 13.5)),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'FOR A GOOD SCAN',
            style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.6),
          ),
          tip(Icons.wb_sunny_outlined, 'Use good light, near a window if you can'),
          tip(Icons.grid_view_rounded, "Spread the clothes out so they don't overlap"),
          tip(Icons.crop_free_rounded, 'Fit them all in one photo, or take a few'),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Row(
      children: [
        Container(
          width: 3,
          height: 34,
          decoration: BoxDecoration(color: champagne, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 12),
        Icon(icon, size: 20, color: deepGold),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: ink, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3),
          ),
        ),
      ],
    ),
  );
}

/// The price list for one service, with a picture for each kind of clothing, to pick from by hand.
Future<CatalogItem?> pickCatalogItem(BuildContext context, {required Cart cart, required String service}) {
  final catalog = cart.catalog!;
  final all = [
    for (final i in catalog.items)
      if (i.service == service) i,
  ];
  final categories = {for (final i in all) i.category}.toList();
  var query = '';
  String? category;
  return showModalBottomSheet<CatalogItem>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheet) {
        final items = [
          for (final i in all)
            if ((category == null || i.category == category) && i.name.toLowerCase().contains(query.toLowerCase())) i,
        ];
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .78,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Enter manually',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ink),
                      ),
                      Text('$service · tap a piece to add it', style: const TextStyle(color: muted, fontSize: 13)),
                      const SizedBox(height: 12),
                      TextField(
                        decoration: const InputDecoration(hintText: 'Search clothes', prefixIcon: Icon(Icons.search_rounded)),
                        onChanged: (v) => setSheet(() => query = v.trim()),
                      ),
                    ],
                  ),
                ),
                if (categories.length > 1)
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      children: [
                        for (final c in [null, ...categories])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(c ?? 'All'),
                              selected: category == c,
                              showCheckmark: false,
                              selectedColor: midnight,
                              labelStyle: TextStyle(color: category == c ? Colors.white : ink, fontWeight: FontWeight.w600),
                              onSelected: (_) => setSheet(() => category = c),
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Expanded(
                  child: items.isEmpty
                      ? const EmptyNote(icon: Icons.search_off_rounded, title: 'Nothing matches')
                      : GridView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: .78,
                          ),
                          itemCount: items.length,
                          itemBuilder: (context, i) => Pressable(
                            onTap: () => Navigator.pop(context, items[i]),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: hairline),
                              ),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: Container(
                                      width: double.infinity,
                                      decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(14)),
                                      alignment: Alignment.center,
                                      child: ArtImage(Art.forItem(items[i].name), size: 44),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    items[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: ink),
                                  ),
                                  Text(
                                    rupees(items[i].price),
                                    style: const TextStyle(color: deepGold, fontWeight: FontWeight.w700, fontSize: 13),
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
        );
      },
    ),
  );
}
