import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../place.dart';
import '../state.dart';
import '../ui.dart';
import 'admin.dart' show plain, readNumber;
import 'price_scan.dart';

/// A laundry's own page: its details, logo, services, categories and prices.
class ShopView extends StatefulWidget {
  const ShopView({super.key});

  @override
  State<ShopView> createState() => _ShopViewState();
}

class _ShopViewState extends State<ShopView> {
  MyShop? _shop;
  String? _error, _service;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _run(() => api.get('shop'));
  }

  /// Every change answers with the whole shop, so the screen always shows what is saved.
  Future<void> _run(Future<dynamic> Function() request) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final shop = MyShop.fromJson(await request());
      if (mounted) setState(() => _shop = shop);
    } on ApiException catch (e) {
      if (!mounted) return;
      _shop == null ? setState(() => _error = e.message) : showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logoMenu() async {
    ListTile choice(IconData icon, String text, Object value) => ListTile(leading: Icon(icon), title: Text(text), onTap: () => Navigator.pop(context, value));
    final chosen = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            choice(Icons.photo_camera_outlined, 'Take a photo', ImageSource.camera),
            choice(Icons.photo_library_outlined, 'Choose from gallery', ImageSource.gallery),
            if (_shop!.logo != null) choice(Icons.delete_outline_rounded, 'Remove logo', 'remove'),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    if (chosen is! ImageSource) return _run(() => api.delete('shop/logo'));
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: chosen, maxWidth: 512, maxHeight: 512);
    } on PlatformException {
      if (mounted) showMessage(context, 'Allow camera and photo access in your phone settings to add a logo.');
      return;
    }
    if (file != null && mounted) await _run(() => api.upload('shop/logo', 'logo', file!.path));
  }

  Future<void> _open(Widget screen) async {
    final saved = await Navigator.push<dynamic>(context, MaterialPageRoute(builder: (_) => screen));
    if (saved != null && mounted) setState(() => _shop = MyShop.fromJson(saved));
  }

  Future<void> _rename(String service, [String? category]) async {
    final name = await askText(context, title: category == null ? 'Rename service' : 'Rename category', initial: category ?? service, maxLength: 40);
    if (name == null || name.isEmpty || !mounted) return;
    await _run(() => api.post('shop/groups', {'service': service, 'category': category, 'newName': name}));
    if (category == null && mounted && _shop!.services.contains(name)) setState(() => _service = name);
  }

  Future<void> _remove(String service, [String? category]) async {
    final count = _shop!.items.where((i) => i.service == service && (category == null || i.category == category)).length;
    final sure = await confirm(
      context,
      title: 'Delete ${category ?? service}?',
      text: 'This also deletes its $count ${count == 1 ? 'item' : 'items'}. Past orders are not affected.',
      action: 'Delete',
    );
    if (sure && mounted) await _run(() => api.post('shop/groups', {'service': service, 'category': category, 'newName': null}));
  }

  @override
  Widget build(BuildContext context) {
    final shop = _shop;
    if (_error != null) return ErrorNote(message: _error!, onRetry: () => _run(() => api.get('shop')));
    if (shop == null) return const PageLoader();
    final service = shop.services.contains(_service) ? _service! : shop.services.firstOrNull;
    final categories = <String, List<CatalogItem>>{};
    for (final i in shop.items.where((i) => i.service == service)) {
      categories.putIfAbsent(i.category, () => []).add(i);
    }
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: () => _run(() => api.get('shop')),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                      child: Row(
                        children: [
                          Semantics(
                            button: true,
                            container: true,
                            label: 'Change logo',
                            child: InkWell(
                              onTap: _logoMenu,
                              borderRadius: BorderRadius.circular(16),
                              child: Stack(
                                alignment: Alignment.bottomRight,
                                children: [
                                  ShopLogo(shop.logo, size: 68),
                                  const CircleAvatar(
                                    radius: 12,
                                    backgroundColor: brandBlue,
                                    child: Icon(Icons.edit_rounded, size: 13, color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  shop.name,
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ink),
                                ),
                                if (shop.area != null) Text(shop.area!, style: const TextStyle(color: muted)),
                                if (shop.phone != null) Text(shop.phone!, style: const TextStyle(color: muted)),
                              ],
                            ),
                          ),
                          IconButton(tooltip: 'Edit shop details', icon: const Icon(Icons.edit_outlined), onPressed: () => _open(ShopForm(shop))),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Open for orders'),
                      subtitle: Text(shop.open ? 'Customers can find and choose your shop' : 'Hidden from customers'),
                      value: shop.open,
                      onChanged: _busy ? null : (v) => _run(() => api.post('shop', shop.details(open: v))),
                    ),
                  ],
                ),
              ),
              SectionTitle(
                'Services and prices',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Prices from a photo',
                      onPressed: () => _open(PriceScanScreen(shop: shop, service: service)),
                      icon: const Icon(Icons.document_scanner_outlined),
                    ),
                    TextButton.icon(
                      onPressed: () => _open(ItemForm(shop: shop, service: service)),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add item'),
                    ),
                  ],
                ),
              ),
              if (service == null)
                const Text('Add your first item, or take a photo of your price list to add many at once.', style: TextStyle(color: muted))
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final s in shop.services)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(label: Text(s), selected: s == service, onSelected: (_) => setState(() => _service = s)),
                              ),
                          ],
                        ),
                      ),
                    ),
                    _GroupMenu(label: service, onRename: () => _rename(service), onDelete: () => _remove(service)),
                  ],
                ),
                const SizedBox(height: 8),
                for (final MapEntry(key: category, value: items) in categories.entries)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        key: PageStorageKey('$service/$category'),
                        initiallyExpanded: categories.length == 1,
                        title: Text(category, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(items.length == 1 ? '1 item' : '${items.length} items'),
                        controlAffinity: ListTileControlAffinity.leading,
                        trailing: _GroupMenu(label: category, onRename: () => _rename(service, category), onDelete: () => _remove(service, category)),
                        children: [
                          for (final i in items)
                            ListTile(
                              title: Text(i.name, style: TextStyle(color: i.active ? ink : muted)),
                              subtitle: i.active ? null : const Text('Not offered now'),
                              trailing: Text(rupees(i.price), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                              onTap: () => _open(ItemForm(shop: shop, item: i)),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        if (_busy) const LinearProgressIndicator(),
      ],
    );
  }
}

class _GroupMenu extends StatelessWidget {
  const _GroupMenu({required this.label, required this.onRename, required this.onDelete});
  final String label;
  final VoidCallback onRename, onDelete;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    tooltip: 'Change $label',
    onSelected: (action) => action(),
    itemBuilder: (_) => [PopupMenuItem(value: onRename, child: const Text('Rename')), PopupMenuItem(value: onDelete, child: const Text('Delete'))],
  );
}

/// Pops the saved shop.
class ShopForm extends StatefulWidget {
  const ShopForm(this.shop, {super.key});
  final MyShop shop;

  @override
  State<ShopForm> createState() => _ShopFormState();
}

class _ShopFormState extends State<ShopForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.shop.name);
  late final _about = TextEditingController(text: widget.shop.about);
  late final _area = TextEditingController(text: widget.shop.area);
  late final _phone = TextEditingController(text: widget.shop.phone);

  @override
  void dispose() {
    for (final c in [_name, _about, _area, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Place? _place;

  Future<void> _locate() async {
    final place = await Place.ask();
    if (mounted) setState(() => _place = place);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    String? text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final saved = await api.post('shop', {
      'name': _name.text.trim(),
      'about': text(_about),
      'area': text(_area),
      'phone': text(_phone),
      'open': widget.shop.open,
      'latitude': _place?.lat,
      'longitude': _place?.lng,
    });
    if (mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    return Scaffold(
      appBar: AppBar(title: const Text('Shop details')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Shop name'),
              validator: (v) => v!.trim().isEmpty ? 'Required' : null,
            ),
            gap,
            TextFormField(
              controller: _area,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Area or address (optional)'),
            ),
            gap,
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone (optional)'),
            ),
            gap,
            TextFormField(
              controller: _about,
              maxLength: 300,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'About your shop (optional)'),
            ),
            gap,
            Text(
              _place != null
                  ? 'Location found. Save to keep it.'
                  : widget.shop.located
                  ? 'Your shop has a location, so nearby customers can find it.'
                  : 'Add your location while you are at the shop, so nearby customers can find it.',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 8),
            BusyButton(
              label: widget.shop.located ? 'Update location to where I am' : 'Use my current location',
              icon: Icons.my_location_rounded,
              tonal: true,
              onPressed: _locate,
            ),
            gap,
            BusyButton(label: 'Save', onPressed: _save),
          ],
        ),
      ),
    );
  }
}

/// Adds or changes one price. Typing a new service or category creates it. Pops the saved shop.
class ItemForm extends StatefulWidget {
  const ItemForm({super.key, required this.shop, this.item, this.service});
  final MyShop shop;
  final CatalogItem? item;
  final String? service;

  @override
  State<ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<ItemForm> {
  final _form = GlobalKey<FormState>();
  late final _service = TextEditingController(text: widget.item?.service ?? widget.service);
  late final _category = TextEditingController(text: widget.item?.category);
  late final _name = TextEditingController(text: widget.item?.name);
  late final _price = TextEditingController(text: widget.item == null ? '' : plain(widget.item!.price));
  late bool _active = widget.item?.active ?? true;

  @override
  void dispose() {
    for (final c in [_service, _category, _name, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final id = widget.item?.id;
    final saved = await api.post(id == null ? 'shop/items' : 'shop/items/$id', {
      'service': _service.text.trim(),
      'category': _category.text.trim(),
      'name': _name.text.trim(),
      'price': readNumber(_price.text, 100000),
      'active': _active,
    });
    if (mounted) Navigator.pop(context, saved);
  }

  Future<void> _delete() async {
    final sure = await confirm(context, title: 'Delete ${widget.item!.name}?', text: 'Past orders are not affected.', action: 'Delete');
    if (!sure) return;
    try {
      final saved = await api.delete('shop/items/${widget.item!.id}');
      if (mounted) Navigator.pop(context, saved);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Widget _choice(TextEditingController controller, String label, List<String> options) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextFormField(
        controller: controller,
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: label, helperText: 'Choose one below or type a new one'),
        onChanged: (_) => setState(() {}),
        validator: _required,
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final o in options) ChoiceChip(label: Text(o), selected: controller.text.trim() == o, onSelected: (_) => setState(() => controller.text = o)),
        ],
      ),
      const SizedBox(height: 16),
    ],
  );

  static String? _required(String? v) => v!.trim().isEmpty ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    final categories = {
      for (final i in shop.items)
        if (i.service == _service.text.trim()) i.category,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null ? 'Add item' : 'Edit item'),
        actions: [if (widget.item != null) IconButton(tooltip: 'Delete item', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete)],
      ),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextFormField(
                controller: _name,
                maxLength: 80,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Item, for example Shirt'),
                validator: _required,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Price per piece', prefixText: '₹ '),
                validator: (v) => (readNumber(v!, 100000) ?? 0) >= 1 ? null : 'Enter a price from 1 to 100000',
              ),
              const SizedBox(height: 20),
              _choice(_service, 'Service', shop.services),
              _choice(_category, 'Category', categories.toList()),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Offered now'),
                subtitle: const Text('Turn off to hide it without deleting it'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              const SizedBox(height: 12),
              BusyButton(label: 'Save', onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
