import 'dart:async';
import 'dart:math';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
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

  Slot? get _pickupSlot => _now ? _times?.now : _pickup;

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
    final order = Order.fromJson(await api.post('orders', {
      'id': _orderId,
      'shopId': cart.catalog!.shop.id,
      'lines': cart.linesJson,
      'addressId': _address!.id,
      'pickupNow': _now,
      'pickupFrom': _pickupSlot!.from.toIso8601String(),
      'deliveryFrom': _delivery!.from.toIso8601String(),
      'preferences': _preferences.toList(),
      'instructions': _instructions.text.trim(),
      'useCoins': _discount > 0,
      'expectedTotal': cart.total - _discount,
      'donatePieces': _donate,
    }));
    cart.clear();
    if (mounted) Navigator.pop(context, order);
  }

  @override
  Widget build(BuildContext context) {
    final addresses = _addresses;
    final missing = _address == null ? 'Add an address' : _pickupSlot == null ? 'Choose a pickup time' : _delivery == null ? 'Choose a delivery time' : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Schedule')),
      body: _error != null
          ? ErrorNote(message: _error!, onRetry: _load)
          : addresses == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  SectionTitle('Address', trailing: TextButton.icon(onPressed: _addAddress, icon: const Icon(Icons.add_rounded), label: const Text('New'))),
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
                      _delivery = null;
                    }),
                  ),
                  if (!_now) ...[
                    const SizedBox(height: 8),
                    SlotPicker(
                      slots: _pickups,
                      selected: _pickup,
                      onSelected: (s) => setState(() {
                        _pickup = s;
                        _delivery = null;
                      }),
                    ),
                  ],
                  const SectionTitle('Delivery'),
                  if (_pickupSlot == null)
                    const Text('Choose a pickup time first.', style: TextStyle(color: muted))
                  else
                    SlotPicker(
                      key: ValueKey((_now, _pickupSlot!.from)),
                      slots: Slot.deliverable(_deliveries, _pickupSlot!, cart.catalog!.turnaround),
                      selected: _delivery,
                      onSelected: (s) => setState(() => _delivery = s),
                    ),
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
                  const Row(children: [
                    Icon(Icons.payments_outlined, color: brandTeal),
                    SizedBox(width: 10),
                    Expanded(child: Text('Pay in cash on delivery. We count your clothes with you at pickup.')),
                  ]),
                ]),
      bottomNavigationBar: addresses == null || _error != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: BusyButton(label: missing ?? 'Place order · ${rupees(cart.total - _discount)}', onPressed: missing == null ? _place : null),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: on ? const Color(0xFFB7E2C6) : hairline)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.volunteer_activism_rounded, color: green, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Donate old clothes', style: TextStyle(fontWeight: FontWeight.w800, color: ink, fontSize: 15)),
                Text(
                  coinsPerPiece > 0
                      ? 'We collect them with this pickup and pass them on to people who need them. Get $coinsPerPiece coins a piece.'
                      : 'We collect them with this pickup and pass them on to people who need them.',
                  style: const TextStyle(color: muted, fontSize: 12.5),
                ),
              ]),
            ),
            Switch(value: on, activeTrackColor: green, onChanged: (v) => onChanged(v ? 1 : 0)),
          ]),
          if (on) ...[
            const SizedBox(height: 6),
            Row(children: [
              const SizedBox(width: 40),
              const Expanded(child: Text('Pieces to donate', style: TextStyle(color: ink, fontWeight: FontWeight.w600))),
              IconButton.outlined(tooltip: 'One less', onPressed: () => onChanged(pieces - 1), icon: const Icon(Icons.remove_rounded, size: 18)),
              SizedBox(width: 36, child: Text('$pieces', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink))),
              IconButton.outlined(tooltip: 'One more', onPressed: pieces < most ? () => onChanged(pieces + 1) : null, icon: const Icon(Icons.add_rounded, size: 18)),
            ]),
            Padding(
              padding: const EdgeInsets.only(left: 40, top: 2),
              child: Text(
                coinsPerPiece > 0 ? 'Keep them in a separate bag. You get ${pieces * coinsPerPiece} coins once the laundry collects them.' : 'Keep them in a separate bag for the laundry.',
                style: const TextStyle(color: green, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ]),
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
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
    ]);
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
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 4, children: [
        for (final p in options) FilterChip(label: Text(p), selected: selected.contains(p), onSelected: (on) => _toggle(p, on)),
      ]);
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
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 48,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final d in days)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text(DateFormat('EEE d MMM').format(d)), selected: d == _day, onSelected: (_) => setState(() => _day = d)),
            ),
        ]),
      ),
      const SizedBox(height: 4),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final s in widget.slots)
          if (s.day == _day)
            ChoiceChip(
              label: Text(s.time),
              selected: s.from == widget.selected?.from,
              selectedColor: brandYellow,
              onSelected: (_) => widget.onSelected(s),
            ),
      ]),
    ]);
  }
}

/// Pops the saved [Address].
class AddressForm extends StatefulWidget {
  const AddressForm({super.key});

  @override
  State<AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<AddressForm> {
  final _form = GlobalKey<FormState>();
  final _values = <String, String>{};
  String _label = 'Home';

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    _form.currentState!.save();
    final address = Address.fromJson(await api.post('addresses', {..._values, 'label': _label}));
    if (mounted) Navigator.pop(context, address);
  }

  Widget _field(String key, String label, {bool optional = false, TextInputType? type, String? initial, Iterable<String>? hints}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          initialValue: initial,
          decoration: InputDecoration(labelText: optional ? '$label (optional)' : label),
          keyboardType: type,
          autofillHints: hints,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          validator: (v) => !optional && (v ?? '').trim().isEmpty ? 'Required' : null,
          onSaved: (v) => _values[key] = v!.trim(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New address')),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Home', label: Text('Home')),
                ButtonSegment(value: 'Work', label: Text('Work')),
                ButtonSegment(value: 'Other', label: Text('Other')),
              ],
              selected: {_label},
              onSelectionChanged: (s) => setState(() => _label = s.first),
            ),
            const SizedBox(height: 18),
            _field('street', 'House no. and street', hints: const [AutofillHints.streetAddressLine1]),
            _field('landmark', 'Landmark', optional: true),
            _field('city', 'City', hints: const [AutofillHints.addressCity]),
            _field('state', 'State', hints: const [AutofillHints.addressState]),
            _field('pincode', 'PIN code', type: TextInputType.number, hints: const [AutofillHints.postalCode]),
            _field('contactPhone', 'Phone for pickup', type: TextInputType.phone, initial: session.account?.phone),
            BusyButton(label: 'Save address', onPressed: _save),
          ]),
        ),
      ),
    );
  }
}
