import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../place.dart';
import '../razorpay.dart';
import '../state.dart';
import '../ui.dart';
import 'cart.dart';

String newUuid() {
  final r = Random.secure();
  final b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Choices that rule each other out.
const _exclusive = [
  {'Light starch', 'Heavy starch'},
  {'On hanger', 'Folded'},
];

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  /// Kept for the whole checkout, so a retry can't create a second order.
  final _orderId = newUuid();
  final _instructions = TextEditingController();
  Set<String> _preferences = {};
  List<Address>? _addresses;
  List<Slot> _pickups = [], _deliveries = [];
  Address? _address;
  Slot? _pickup, _delivery;
  Times? _times;

  /// "Book now": picked up within the hour instead of in a chosen slot.
  bool _now = false;
  String? _error;
  Wallet? _wallet;
  bool _useCoins = true;

  /// Old clothes to give away with this pickup.
  int _donate = 0;

  /// Pay online through Razorpay now, instead of cash on delivery.
  bool _online = false;

  /// The server's ids for photos already sent, by their path on this phone, so a retry doesn't send them again.
  final _photoIds = <String, String>{};

  /// Sends the clothes' photos, each once even when several lines share a scan, to be kept with the order.
  Future<void> _sendPhotos() async {
    for (final path in {for (final l in cart.lines.values) ?l.photo}) {
      if (_photoIds.containsKey(path)) continue;
      if (!File(path).existsSync()) throw ApiException('A photo is no longer on your phone. Go back to your cart and add it again.');
      _photoIds[path] = (await api.upload('photos', 'photo', path))['id'];
    }
  }

  Slot? get _pickupSlot => _now ? _times?.now : _pickup;

  /// Care preferences, instructions and giving clothes away are optional, so they start folded away.
  bool get _extrasUsed => _preferences.isNotEmpty || _instructions.text.trim().isNotEmpty || _donate > 0;

  /// After a pickup time is chosen, the earliest delivery the laundry can make; the customer can pick another.
  void _pickDelivery() {
    final pickup = _pickupSlot;
    _delivery = pickup == null ? null : Slot.deliverable(_deliveries, pickup, cart.catalog!.turnaround).firstOrNull;
  }

  int get _possible => _wallet?.discount(cart.subtotal) ?? 0;
  int get _discount => _useCoins ? _possible : 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final (addresses, times, wallet, _) = await (api.addresses(), api.slots(), api.wallet(), cart.refreshPrices()).wait;
      if (!mounted) return;
      setState(() {
        _wallet = wallet;
        _times = times;
        _now = _now && times.now != null;
        _pickups = times.pickups;
        _deliveries = times.deliveries;
        _address = addresses.firstOrNull;
        _addresses = addresses;
      });
    } on ParallelWaitError catch (e) {
      final (a, b, c, d) = e.errors as (AsyncError?, AsyncError?, AsyncError?, AsyncError?);
      final cause = (a ?? b ?? c ?? d)?.error;
      if (mounted) setState(() => _error = cause is ApiException ? cause.message : 'Something went wrong. Please try again.');
    }
  }

  Future<void> _addAddress() async {
    final address = await Navigator.push<Address>(context, MaterialPageRoute(builder: (_) => const AddressForm()));
    if (address == null || !mounted) return;
    setState(() {
      _addresses = [..._addresses!, address];
      _address = address;
    });
  }

  Future<void> _place() async {
    try {
      await _send();
    } on ApiException catch (e) {
      if (e.code == 'prices-changed') {
        final (wallet, _) = await (api.wallet(), cart.refreshPrices()).wait;
        if (mounted) setState(() => _wallet = wallet);
      }
      rethrow;
    }
  }

  Future<void> _send() async {
    await _sendPhotos();
    final order = Order.fromJson(
      await api.post('orders', {
        'id': _orderId,
        'shopId': cart.catalog!.shop.id,
        'lines': cart.linesJson(_photoIds),
        'addressId': _address!.id,
        'pickupNow': _now,
        'pickupFrom': _pickupSlot!.from.toIso8601String(),
        'deliveryFrom': _delivery!.from.toIso8601String(),
        'preferences': _preferences.toList(),
        'instructions': _instructions.text.trim(),
        'useCoins': _discount > 0,
        'expectedTotal': cart.total - _discount,
        'donatePieces': _donate,
        'payOnline': _online,
      }),
    );
    cart.clear();
    // The order waits as "payment pending" until Razorpay says it's paid; its page checks when the customer comes back.
    if (_online && mounted) await payOnline(context, order.id);
    if (mounted) Navigator.pop(context, order);
  }

  @override
  Widget build(BuildContext context) {
    final addresses = _addresses;
    final missing = _address == null
        ? 'Add an address'
        : _pickupSlot == null
        ? 'Choose a pickup time'
        : _delivery == null
        ? 'Choose a delivery time'
        : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Book pickup')),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : addresses == null
          ? const PageLoader()
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SectionTitle(
                  'Address',
                  trailing: TextButton.icon(onPressed: _addAddress, icon: const Icon(Icons.add_rounded), label: const Text('New')),
                ),
                if (addresses.isEmpty) const Text('Add the address where we should collect and return your clothes.', style: TextStyle(color: muted)),
                for (final a in addresses)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      onTap: () => setState(() => _address = a),
                      leading: Icon(a == _address ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: brandBlue),
                      title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${a.full}\n${a.phone}'),
                      selected: a == _address,
                    ),
                  ),
                const SectionTitle('Pickup'),
                PickupModePicker(
                  times: _times!,
                  now: _now,
                  onChanged: (now) => setState(() {
                    _now = now;
                    _pickDelivery();
                  }),
                ),
                if (!_now) ...[
                  const SizedBox(height: 8),
                  SlotPicker(
                    slots: _pickups,
                    selected: _pickup,
                    onSelected: (s) => setState(() {
                      _pickup = s;
                      _pickDelivery();
                    }),
                  ),
                ],
                const SectionTitle('Delivery'),
                if (_pickupSlot == null)
                  const Text('Choose a pickup time first. The earliest delivery is then picked for you.', style: TextStyle(color: muted))
                else
                  SlotPicker(
                    key: ValueKey((_now, _pickupSlot!.from)),
                    slots: Slot.deliverable(_deliveries, _pickupSlot!, cart.catalog!.turnaround),
                    selected: _delivery,
                    onSelected: (s) => setState(() => _delivery = s),
                  ),
                const SizedBox(height: 12),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    initiallyExpanded: _extrasUsed,
                    leading: const Icon(Icons.tune_rounded, color: brandBlue),
                    title: const Text('Care and instructions', style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('Optional: how to wash, a gate code, giving old clothes away'),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionTitle('Care preferences'),
                      PreferencePicker(options: cart.catalog!.preferences, selected: _preferences, onChanged: (p) => setState(() => _preferences = p)),
                      const SectionTitle('Instructions'),
                      TextField(
                        controller: _instructions,
                        maxLength: 500,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(hintText: 'Gate code, when to call, anything we should take care with'),
                      ),
                      DonateCard(
                        pieces: _donate,
                        coinsPerPiece: _wallet?.on ?? false ? _wallet!.coinsPerDonatedPiece : 0,
                        onChanged: (n) => setState(() => _donate = n),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (_possible > 0)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                      secondary: const Icon(Icons.monetization_on_rounded, color: coinGold),
                      title: Text('Use ${_possible * _wallet!.coinsPerRupee} coins'),
                      subtitle: Text('Save ${rupees(_possible)} on this order'),
                      value: _useCoins,
                      onChanged: (v) => setState(() => _useCoins = v),
                    ),
                  ),
                CartSummary(cart, discount: _discount),
                const SectionTitle('Payment'),
                PaymentChoice(online: _online, onChanged: (v) => setState(() => _online = v)),
              ],
            ),
      bottomNavigationBar: addresses == null || _error != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: BusyButton(
                  label: missing ?? '${_online ? 'Pay' : 'Place order'} · ${rupees(cart.total - _discount)}',
                  onPressed: missing == null ? _place : null,
                ),
              ),
            ),
    );
  }
}

/// Old clothes the laundry collects with the pickup and passes on to people who need them.
class DonateCard extends StatelessWidget {
  const DonateCard({super.key, required this.pieces, required this.coinsPerPiece, required this.onChanged});
  final int pieces, coinsPerPiece;
  final ValueChanged<int> onChanged;

  static const most = 30;
  static const green = Color(0xFF1A8F4C);

  @override
  Widget build(BuildContext context) {
    final on = pieces > 0;
    return Card(
      color: on ? const Color(0xFFEFF8F2) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: on ? const Color(0xFFB7E2C6) : hairline),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.volunteer_activism_rounded, color: green, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Donate old clothes',
                        style: TextStyle(fontWeight: FontWeight.w800, color: ink, fontSize: 15),
                      ),
                      Text(
                        coinsPerPiece > 0
                            ? 'We collect them with this pickup and pass them on to people who need them. Get $coinsPerPiece coins a piece.'
                            : 'We collect them with this pickup and pass them on to people who need them.',
                        style: const TextStyle(color: muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                Switch(value: on, activeTrackColor: green, onChanged: (v) => onChanged(v ? 1 : 0)),
              ],
            ),
            if (on) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const SizedBox(width: 40),
                  const Expanded(
                    child: Text(
                      'Pieces to donate',
                      style: TextStyle(color: ink, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton.outlined(tooltip: 'One less', onPressed: () => onChanged(pieces - 1), icon: const Icon(Icons.remove_rounded, size: 18)),
                  SizedBox(
                    width: 36,
                    child: Text(
                      '$pieces',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink),
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: 'One more',
                    onPressed: pieces < most ? () => onChanged(pieces + 1) : null,
                    icon: const Icon(Icons.add_rounded, size: 18),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 40, top: 2),
                child: Text(
                  coinsPerPiece > 0
                      ? 'Keep them in a separate bag. You get ${pieces * coinsPerPiece} coins once the laundry collects them.'
                      : 'Keep them in a separate bag for the laundry.',
                  style: const TextStyle(color: green, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Now" or "Schedule". Now is offered only during the hours the server allows.
class PickupModePicker extends StatelessWidget {
  const PickupModePicker({super.key, required this.times, required this.now, required this.onChanged});
  final Times times;
  final bool now;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final open = times.now != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<bool>(
          expandedInsets: EdgeInsets.zero,
          segments: [
            ButtonSegment(value: true, icon: const Icon(Icons.bolt_rounded), label: const Text('Book now'), enabled: open),
            const ButtonSegment(value: false, icon: Icon(Icons.event_outlined), label: Text('Schedule')),
          ],
          selected: {now},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
        const SizedBox(height: 8),
        Text(
          !open
              ? 'Book now is open from ${times.nowHours}. Choose a pickup time for now.'
              : now
              ? 'We pick up within about ${times.nowMinutes} minutes, by ${DateFormat('h:mm a').format(times.now!.to)}.'
              : 'Or book now, and we pick up within about ${times.nowMinutes} minutes.',
          style: const TextStyle(color: muted),
        ),
      ],
    );
  }
}

class PreferencePicker extends StatelessWidget {
  const PreferencePicker({super.key, required this.options, required this.selected, required this.onChanged});
  final List<String> options;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  void _toggle(String p, bool on) {
    final next = {...selected}..remove(p);
    if (on) {
      for (final group in _exclusive) {
        if (group.contains(p)) next.removeAll(group);
      }
      next.add(p);
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [for (final p in options) FilterChip(label: Text(p), selected: selected.contains(p), onSelected: (on) => _toggle(p, on))],
  );
}

class SlotPicker extends StatefulWidget {
  const SlotPicker({super.key, required this.slots, required this.selected, required this.onSelected});
  final List<Slot> slots;
  final Slot? selected;
  final ValueChanged<Slot> onSelected;

  @override
  State<SlotPicker> createState() => _SlotPickerState();
}

class _SlotPickerState extends State<SlotPicker> {
  late DateTime? _day = widget.selected?.day ?? widget.slots.firstOrNull?.day;

  @override
  Widget build(BuildContext context) {
    if (widget.slots.isEmpty) return const Text('No times available.', style: TextStyle(color: muted));
    final days = {for (final s in widget.slots) s.day};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final d in days)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: Text(DateFormat('EEE d MMM').format(d)), selected: d == _day, onSelected: (_) => setState(() => _day = d)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in widget.slots)
              if (s.day == _day)
                ChoiceChip(label: Text(s.time), selected: s.from == widget.selected?.from, selectedColor: brandYellow, onSelected: (_) => widget.onSelected(s)),
          ],
        ),
      ],
    );
  }
}

/// Pops the saved [Address].
class AddressForm extends StatefulWidget {
  const AddressForm({super.key, this.editing});

  /// The address being changed; null for a new one.
  final Address? editing;

  @override
  State<AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<AddressForm> {
  final _form = GlobalKey<FormState>();
  late final _fields = {
    for (final key in ['street', 'landmark', 'city', 'state', 'pincode', 'contactPhone']) key: TextEditingController(text: _start(key)),
  };
  late String _label = switch (widget.editing?.label) {
    null => 'Home',
    final l when const {'Home', 'Work', 'Other'}.contains(l) => l,
    _ => 'Other',
  };

  String? _start(String key) {
    final a = widget.editing;
    if (a == null) return key == 'contactPhone' ? session.account?.phone : null;
    return switch (key) {
      'street' => a.street,
      'landmark' => a.landmark,
      'city' => a.city,
      'state' => a.state,
      'pincode' => a.pincode,
      _ => a.phone,
    };
  }

  bool _locating = false;

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Fills the form from where the phone is. The customer checks it and adds the house number.
  Future<void> _useLocation() async {
    setState(() => _locating = true);
    try {
      final place = await Place.ask();
      final found = await addressAt(place.lat, place.lng);
      if (!mounted) return;
      if (found == null) return showMessage(context, "Couldn't find the address here. Please type it.");
      setState(() {
        for (final MapEntry(:key, :value) in found.entries) {
          if (value.isNotEmpty) _fields[key]!.text = value;
        }
      });
      showMessage(context, 'Filled from your location. Check it and add your house or flat number.');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final address = Address.fromJson(
      await api.post(widget.editing == null ? 'addresses' : 'addresses/${widget.editing!.id}', {
        for (final MapEntry(:key, :value) in _fields.entries) key: value.text.trim(),
        'label': _label,
      }),
    );
    if (mounted) Navigator.pop(context, address);
  }

  Widget _field(String key, String label, {bool optional = false, TextInputType? type, Iterable<String>? hints}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: _fields[key],
      decoration: InputDecoration(labelText: optional ? '$label (optional)' : label),
      keyboardType: type,
      autofillHints: hints,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      validator: (v) => !optional && (v ?? '').trim().isEmpty ? 'Required' : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.editing == null ? 'New address' : 'Edit address')),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'Home', label: Text('Home')),
                  ButtonSegment(value: 'Work', label: Text('Work')),
                  ButtonSegment(value: 'Other', label: Text('Other')),
                ],
                selected: {_label},
                onSelectionChanged: (s) => setState(() => _label = s.first),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _locating ? null : _useLocation,
                  icon: _locating
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.my_location_rounded),
                  label: Text(_locating ? 'Finding you…' : 'Use my current location'),
                ),
              ),
              const SizedBox(height: 16),
              _field('street', 'House no. and street', hints: const [AutofillHints.streetAddressLine1]),
              _field('landmark', 'Landmark', optional: true),
              _field('city', 'City', hints: const [AutofillHints.addressCity]),
              _field('state', 'State', hints: const [AutofillHints.addressState]),
              _field('pincode', 'PIN code', type: TextInputType.number, hints: const [AutofillHints.postalCode]),
              _field('contactPhone', 'Phone for pickup', type: TextInputType.phone),
              BusyButton(label: 'Save address', onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pays an order online with Razorpay's checkout inside the app. True when Razorpay's checkout says it's paid;
/// the order's page then asks the server, which asks Razorpay, before anything counts.
Future<bool> payOnline(BuildContext context, String orderId) async {
  try {
    final start = await api.post('orders/$orderId/pay');
    final result = await payInApp(start['checkout']);
    if (result.end == CheckoutEnd.failed && context.mounted) {
      showMessage(context, "The payment didn't go through${result.message == null ? '' : ': ${result.message}'}. Tap Pay now to try again.");
    }
    return result.end == CheckoutEnd.paid;
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e.message);
    return false;
  }
}

/// Cash on delivery or online, as two cards; the chosen one is navy with a gold tick.
class PaymentChoice extends StatelessWidget {
  const PaymentChoice({super.key, required this.online, required this.onChanged});
  final bool online;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget option(bool value, IconData icon, String title, String text) {
      final on = online == value;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Semantics(
          selected: on,
          button: true,
          child: Pressable(
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: on
                    ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A6B72), midnight])
                    : const LinearGradient(colors: [Colors.white, Color(0xFFF1F4F9)]),
                border: Border.all(color: on ? const Color(0x40FFFFFF) : hairline),
                boxShadow: on ? const [BoxShadow(color: Color(0x330B3C42), blurRadius: 14, offset: Offset(0, 6))] : null,
              ),
              child: Row(
                children: [
                  Icon(icon, color: on ? brandYellow : midnight, size: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: on ? Colors.white : ink),
                        ),
                        const SizedBox(height: 2),
                        Text(text, style: TextStyle(fontSize: 12.5, color: on ? const Color(0xCCFFFFFF) : muted)),
                      ],
                    ),
                  ),
                  Icon(on ? Icons.check_circle_rounded : Icons.radio_button_off_rounded, color: on ? brandYellow : muted),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        option(false, Icons.payments_outlined, 'Cash on delivery', 'Pay when your clothes come back. We count them with you at pickup.'),
        option(true, Icons.credit_card_rounded, 'Pay online', 'UPI, card or net banking on Razorpay. Test mode: no real money is taken.'),
      ],
    );
  }
}

/// The address at a point, from OpenStreetMap, to fill the form. Null when it can't be found.
Future<Map<String, String>?> addressAt(double lat, double lng) async {
  try {
    final response = await http
        .get(
          Uri.parse('https://nominatim.openstreetmap.org/reverse?format=jsonv2&addressdetails=1&lat=$lat&lon=$lng'),
          headers: {'User-Agent': 'eLaundrySewa app', 'Accept-Language': 'en'},
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return null;
    final a = (jsonDecode(response.body) as Map<String, dynamic>)['address'] as Map<String, dynamic>?;
    if (a == null) return null;
    String join(List<String> keys) => [
      for (final k in keys)
        if (a[k] is String) a[k] as String,
    ].join(', ');
    return {
      'street': join(['house_number', 'building', 'road', 'neighbourhood', 'suburb']),
      'landmark': join(['amenity', 'shop']),
      'city': join(['city']).isNotEmpty
          ? join(['city'])
          : join(['town']).isNotEmpty
          ? join(['town'])
          : join(['village', 'county']),
      'state': join(['state']),
      'pincode': join(['postcode']).replaceAll(' ', ''),
    };
  } on Exception {
    return null;
  }
}
