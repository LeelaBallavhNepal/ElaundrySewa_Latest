import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../app_config.dart';
import '../models.dart';
import '../photos.dart';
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

/// Lets the customer add clothes: tap + on pieces of the price list, which go straight into [cart]; scan a QR tag;
/// or, when the admin has it on, scan a photo of the clothes, whose results are checked before they are added.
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
  late String _service = widget.service;
  String _query = '';
  String? _category;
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

  void _put(CatalogItem item, {bool unsure = false, String? photo}) {
    final same = _found.where((f) => f.item.id == item.id).firstOrNull;
    same == null ? _found.add(_Found(item, 1, unsure: unsure, photo: photo)) : same.count++;
  }

  void _addOne(CatalogItem item) {
    cart.add(item, 1);
    HapticFeedback.selectionClick();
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
      final result = await api.scan(path, shopId: catalog.shop.id, service: _service);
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

  /// The price list entry for something the scan saw but couldn't match. It keeps the scanned photo.
  Future<void> _chooseFor(String unmatched) async {
    final item = await pickCatalogItem(context, cart: cart, service: _service);
    if (item == null || !mounted) return;
    setState(() {
      _unmatched = [
        for (final u in _unmatched)
          if (u != unmatched) u,
      ];
      _put(item, photo: _photo);
    });
  }

  Future<void> _change(_Found found) async {
    final item = await pickCatalogItem(context, cart: cart, service: _service);
    if (item == null || !mounted) return;
    setState(() {
      found
        ..item = item
        ..unsure = false;
    });
  }

  /// A photo of one piece, kept with the order so the laundry's count and the clothes' state can be checked against it.
  Future<void> _itemPhoto(_Found found) async {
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
                    'Photo of ${found.item.name}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Needed for each piece you add by hand. We keep it with your order, so you and the laundry can check what was handed over.',
                    style: TextStyle(color: muted, height: 1.35),
                  ),
                ],
              ),
            ),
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
    final scanned = _photo != null || _found.isNotEmpty || _unmatched.isNotEmpty;
    final canScan = appConfig.photoScan;
    final catalog = cart.catalog!;
    final offered = [
      for (final i in catalog.items)
        if (i.service == _service) i,
    ];
    final categories = {for (final i in offered) i.category}.toList();
    final groups = <String, List<CatalogItem>>{};
    for (final i in offered) {
      if ((_category == null || i.category == _category) && i.name.toLowerCase().contains(_query.toLowerCase())) (groups[i.category] ??= []).add(i);
    }
    Widget chip(String label, bool selected, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: midnight,
        labelStyle: TextStyle(color: selected ? Colors.white : ink, fontWeight: FontWeight.w600),
        onSelected: (_) => onTap(),
      ),
    );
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
                '$_service · ${catalog.shop.name}',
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
      body: ListenableBuilder(
        listenable: cart,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (canScan) _ScanCard(busy: _busy, onCamera: () => _scan(ImageSource.camera), onGallery: () => _scan(ImageSource.gallery)),
            if (_photo != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: ClipRRect(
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
                      'CHECK THESE, THEN ADD THEM',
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
                    TextButton(onPressed: () => _chooseFor(u), child: const Text('Choose')),
                  ],
                ),
              ),
            SizedBox(height: canScan || scanned ? 22 : 8),
            Text(
              canScan ? 'Or pick from the price list' : 'Pick your clothes',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ink, letterSpacing: -.3),
            ),
            const SizedBox(height: 4),
            Text(
              cart.counter ? 'Tap + for each piece.' : 'Tap + for each piece. In your cart you add a photo of them, as proof of what you handed over.',
              style: const TextStyle(color: muted, fontSize: 13.5, height: 1.35),
            ),
            const SizedBox(height: 14),
            TextField(
              decoration: const InputDecoration(hintText: 'Search clothes', prefixIcon: Icon(Icons.search_rounded)),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            if (catalog.services.length > 1) ...[
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final s in catalog.services)
                      chip(
                        s,
                        s == _service,
                        () => setState(() {
                          _service = s;
                          _category = null;
                        }),
                      ),
                  ],
                ),
              ),
            ],
            if (categories.length > 1) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final c in [null, ...categories]) chip(c ?? 'All', _category == c, () => setState(() => _category = c)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (groups.isEmpty) const EmptyNote(icon: Icons.search_off_rounded, title: 'Nothing matches'),
            for (final MapEntry(key: category, value: items) in groups.entries) ...[
              if (groups.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 10),
                  child: Text(
                    category,
                    style: const TextStyle(color: muted, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              TileGrid(
                minTileWidth: 96,
                children: [
                  for (final i in items)
                    PictureTile(
                      name: i.name,
                      lines: [
                        Text(
                          rupees(i.price),
                          style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 13.5),
                        ),
                      ],
                      action: AddButton(
                        label: i.name,
                        wide: true,
                        count: cart.lines[i.id]?.count ?? 0,
                        onAdd: () => _addOne(i),
                        onChanged: (n) => cart.setCount(i, n),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
            ],
            Center(
              child: TextButton.icon(
                onPressed: _scanTags,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                label: const Text('Clothes have a QR tag? Scan the tag'),
              ),
            ),
            if (canScan && !scanned) ...[const SizedBox(height: 12), const _Tips()],
          ],
        ),
      ),
      bottomNavigationBar: _found.isEmpty
          // The live cart pill: tapping it goes to the cart.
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

/// Scanning a photo, when the admin has it on: one dark card with the camera and the gallery.
class _ScanCard extends StatelessWidget {
  const _ScanCard({required this.busy, required this.onCamera, required this.onGallery});
  final bool busy;
  final VoidCallback onCamera, onGallery;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: OutlinedButton.icon(
        onPressed: busy ? null : onTap,
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: Color(0x66FFFFFF)),
          minimumSize: const Size.fromHeight(46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0B3C42), Color(0xFF13565C)]),
        boxShadow: const [BoxShadow(color: Color(0x330B3C42), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.center_focus_strong_rounded, color: champagne),
              SizedBox(width: 10),
              Text(
                'Scan a photo',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Spread the clothes out and take one photo. We find each piece, and you check them.',
            style: TextStyle(fontSize: 13, height: 1.35, color: Color(0xB3FFFFFF)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              button(Icons.photo_camera_outlined, 'Camera', onCamera),
              const SizedBox(width: 10),
              button(Icons.photo_library_outlined, 'Gallery', onGallery),
            ],
          ),
        ],
      ),
    );
  }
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
            // Shrinks rather than spilling over when the row is narrow.
            Flexible(
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12),
              ),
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
                    if (!f.scanned) link(Icons.add_a_photo_outlined, f.photo == null ? 'Add photo (needed)' : 'Change photo', onPhoto),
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
                                      child: ItemPhoto(items[i].name, size: 56),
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
