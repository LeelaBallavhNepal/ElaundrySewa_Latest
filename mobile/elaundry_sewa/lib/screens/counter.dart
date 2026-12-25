import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'cart.dart';
import 'checkout.dart';
import 'scan.dart';

/// A laundry takes in clothes at its counter. Pops the order's id once it is created.
class CounterOrderScreen extends StatefulWidget {
  const CounterOrderScreen({super.key});

  @override
  State<CounterOrderScreen> createState() => _CounterOrderScreenState();
}

class _CounterOrderScreenState extends State<CounterOrderScreen> {
  /// Kept while the screen is open, so a retry can't create a second order.
  final _orderId = newUuid();
  final _cart = Cart(counter: true);
  final _form = GlobalKey<FormState>();
  final _contact = TextEditingController(), _first = TextEditingController(), _last = TextEditingController(), _instructions = TextEditingController();
  Set<String> _preferences = {};
  List<Slot>? _slots;
  Slot? _ready;
  String? _error;

  /// Null until the contact has been looked up.
  List<({String id, String name})>? _found;
  String? _customerId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_contact, _first, _last, _instructions]) {
      c.dispose();
    }
    _cart.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final shop = MyShop.fromJson(await api.get('shop'));
      await _cart.choose(shop.id);
      final slots = [for (final s in await api.get('shop/slots')) Slot.fromJson(s)];
      if (mounted) setState(() => _slots = slots);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _find() async {
    final contact = _contact.text.trim();
    final found = [
      for (final c in await api.get('shop/customers?contact=${Uri.encodeQueryComponent(contact)}')) (id: c['id'] as String, name: c['name'] as String),
    ];
    // Ignore the answer if the contact was edited meanwhile.
    if (!mounted || contact != _contact.text.trim()) return;
    setState(() {
      _found = found;
      _customerId = found.length == 1 ? found.single.id : null;
    });
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    final contact = _contact.text.trim();
    final isEmail = contact.contains('@');
    try {
      final invoice = await api.post('shop/orders', {
        'id': _orderId,
        if (_customerId != null)
          'customerId': _customerId
        else ...{
          'firstName': _first.text.trim(),
          'lastName': _last.text.trim(),
          if (isEmail) 'email': contact else 'phone': contact,
        },
        'lines': _cart.linesJson(),
        'readyFrom': _ready!.from.toIso8601String(),
        'preferences': _preferences.toList(),
        'instructions': _instructions.text.trim(),
        'expectedTotal': _cart.total,
      });
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => MessageScreen(
            title: 'Order ${invoice['number']}',
            note: switch (invoice['emailed']) {
              true => 'Invoice emailed to ${invoice['email']}.',
              _ when invoice['email'] == null => 'This customer has no email. Send them the invoice with Share.',
              false => "The email couldn't be sent. Send the invoice with Share.",
              _ => null,
            },
            message: invoice['message'],
          ),
        ),
        result: invoice['orderId'] as String,
      );
    } on ApiException catch (e) {
      if (e.code == 'prices-changed') await _cart.refreshPrices();
      rethrow;
    }
  }

  Future<void> _scan(String service, {bool byTag = false}) async {
    FocusManager.instance.primaryFocus?.unfocus(); // or the keyboard returns and covers the list
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScanScreen(cart: _cart, service: service, byTag: byTag),
      ),
    );
  }

  Future<void> _addByHand(String service) async {
    FocusManager.instance.primaryFocus?.unfocus(); // or the keyboard returns and covers the list
    final item = await pickCatalogItem(context, cart: _cart, service: service);
    if (item != null) _cart.add(item, 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const PartnerAppBar(title: 'Walk-in order'),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : _slots == null
          ? const PageLoader()
          : ListenableBuilder(listenable: _cart, builder: (context, _) => _content()),
    );
  }

  Widget _content() {
    final missing = _found == null
        ? 'Find the customer'
        : _found!.isNotEmpty && _customerId == null
        ? 'Choose the customer'
        : _cart.lines.isEmpty
        ? 'Add clothes'
        : _ready == null
        ? 'Choose when it is ready'
        : null;
    return Form(
      key: _form,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionTitle('Customer'),
                  TextFormField(
                    controller: _contact,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email or phone number'),
                    onChanged: (_) => setState(() => _found = _customerId = null),
                  ),
                  const SizedBox(height: 10),
                  if (_found == null)
                    BusyButton(label: 'Find customer', icon: Icons.search_rounded, onPressed: _find)
                  else if (_found!.isEmpty) ...[
                    const Text('New customer. The invoice includes their username and a link to create a password.', style: TextStyle(color: muted)),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _first,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(labelText: 'First name'),
                            validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _last,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(labelText: 'Last name', helperText: 'Optional'),
                          ),
                        ),
                      ],
                    ),
                  ] else
                    for (final c in _found!)
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: Icon(c.id == _customerId ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: brandBlue),
                          title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: const Text('Already a customer'),
                          onTap: () => setState(() => _customerId = c.id),
                        ),
                      ),
                  const SectionTitle('Clothes'),
                  for (final s in _cart.catalog!.services)
                    Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.only(left: 16, right: 4),
                        title: Text(s),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(tooltip: 'Add photo: $s', icon: const Icon(Icons.photo_camera_outlined), onPressed: () => _scan(s)),
                            IconButton(tooltip: 'Scan tag: $s', icon: const Icon(Icons.qr_code_scanner_rounded), onPressed: () => _scan(s, byTag: true)),
                            IconButton(tooltip: 'Add by hand: $s', icon: const Icon(Icons.playlist_add_rounded), onPressed: () => _addByHand(s)),
                          ],
                        ),
                      ),
                    ),
                  CartLines(_cart),
                  const SectionTitle('Ready'),
                  SlotPicker(slots: _slots!, selected: _ready, onSelected: (s) => setState(() => _ready = s)),
                  const SectionTitle('Care preferences'),
                  PreferencePicker(options: _cart.catalog!.preferences, selected: _preferences, onChanged: (p) => setState(() => _preferences = p)),
                  const SectionTitle('Instructions'),
                  TextField(
                    controller: _instructions,
                    maxLength: 500,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(hintText: 'Stains, damage, anything to remember'),
                  ),
                  if (_cart.lines.isNotEmpty) CartSummary(_cart),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: BusyButton(label: missing ?? 'Create order · ${rupees(_cart.total)}', onPressed: missing == null ? _create : null),
            ),
          ),
        ],
      ),
    );
  }
}

/// A message to pass on to a customer, such as an invoice with a password link.
class MessageScreen extends StatelessWidget {
  const MessageScreen({super.key, required this.title, required this.message, this.note});
  final String title, message;
  final String? note;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              note!,
              style: const TextStyle(fontWeight: FontWeight.w600, color: ink),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(message, style: const TextStyle(height: 1.5)),
          ),
        ),
        if (message.contains('CreatePassword'))
          const Text('Send this only to the customer. Anyone with the link can open their account.', style: TextStyle(color: muted)),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: message));
                  if (context.mounted) showMessage(context, 'Copied');
                },
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copy'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => SharePlus.instance.share(ShareParams(text: message)),
                icon: const Icon(Icons.share_rounded),
                label: const Text('Share'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
