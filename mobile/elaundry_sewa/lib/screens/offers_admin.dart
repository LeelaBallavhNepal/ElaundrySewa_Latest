import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'offer_push.dart';

/// What each kind of offer is for, as the admin sees it.
const offerKinds = {
  'Banner': 'Banner on the home page',
  'Product': 'Affiliate product link',
  'App': 'App or game link',
  'Ad': 'Ad for "Watch and earn"',
};

/// Styles each kind can have. The first is the default.
const offerStyles = {
  'Banner': {'tip': 'Tip', 'special': 'Special', 'festive': 'Festive (top of the page)', 'deal': 'Discount or offer'},
  'App': {null: 'App', 'game': 'Game'},
};

/// The admin's banners, affiliate links, apps, games and ads.
class OffersAdminScreen extends StatelessWidget {
  const OffersAdminScreen({super.key});

  @override
  Widget build(BuildContext context) => const _OfferList();
}

class _OfferList extends StatefulWidget {
  const _OfferList();

  @override
  State<_OfferList> createState() => _OfferListState();
}

class _OfferListState extends State<_OfferList> {
  Key _list = UniqueKey();
  final _fab = ScrollHider();

  @override
  void dispose() {
    _fab.dispose();
    super.dispose();
  }

  Future<void> _push() async {
    var offers = <Offer>[];
    try {
      offers = [for (final o in await api.get('admin/offers')) Offer.fromJson(o)];
    } on Exception {
      // The push works without a picture.
    }
    if (mounted) await Navigator.push(context, MaterialPageRoute(builder: (_) => OfferPushScreen(offers: offers)));
  }

  Future<void> _edit(Offer? offer) async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => OfferForm(offer: offer)));
    if (changed ?? false) setState(() => _list = UniqueKey());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Offers and ads'),
          actions: [TextButton.icon(onPressed: _push, icon: const Icon(Icons.notifications_active_outlined), label: const Text('Send push'))],
        ),
        floatingActionButton: _fab.hide(FloatingActionButton.extended(onPressed: () => _edit(null), icon: const Icon(Icons.add_rounded), label: const Text('New'))),
        body: _fab.listen(LoadedList<Offer>(
          key: _list,
          load: () async => [for (final o in await api.get('admin/offers')) Offer.fromJson(o)],
          empty: const EmptyNote(icon: Icons.campaign_outlined, title: 'No offers yet', detail: 'Add banners, discounts, affiliate links, games and ads for the customer app.'),
          itemBuilder: (context, o, _) => Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox.square(dimension: 48, child: OfferPicture(o))),
              title: Text(o.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([
                offerStyles[o.kind]?[o.style] ?? offerKinds[o.kind] ?? o.kind,
                if (!o.active) 'Off',
                if (o.endsOn != null) 'Until ${DateFormat('d MMM').format(o.endsOn!)}',
                '${o.opened} taps',
              ].join(' · ')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _edit(o),
            ),
          ),
        )),
      );
}

/// Adds or changes one offer. Pops true when something was saved or deleted.
class OfferForm extends StatefulWidget {
  const OfferForm({super.key, this.offer});
  final Offer? offer;

  @override
  State<OfferForm> createState() => _OfferFormState();
}

class _OfferFormState extends State<OfferForm> {
  final _form = GlobalKey<FormState>();
  late final Offer? _o = widget.offer;
  late String _kind = _o?.kind ?? 'Banner';
  late String? _style = _o?.style;
  late final _title = TextEditingController(text: _o?.title);
  late final _text = TextEditingController(text: _o?.text);
  late final _link = TextEditingController(text: _o?.link);
  late final _goesWith = TextEditingController(text: _o?.goesWith);
  late DateTime? _starts = _o?.startsOn, _ends = _o?.endsOn;
  late bool _active = _o?.active ?? true;
  XFile? _picture;

  @override
  void dispose() {
    for (final c in [_title, _text, _link, _goesWith]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _day(DateTime? d) => d == null ? null : DateFormat('yyyy-MM-dd').format(d);

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final styles = offerStyles[_kind];
    final body = {
      'kind': _kind,
      'title': _title.text,
      'text': _text.text,
      'link': _link.text,
      'style': styles == null ? null : (styles.containsKey(_style) ? _style : styles.keys.first),
      'goesWith': _kind == 'Product' || _style == 'game' ? _goesWith.text : null,
      'startsOn': _day(_starts),
      'endsOn': _day(_ends),
      'active': _active,
    };
    final saved = Offer.fromJson(await api.post(_o == null ? 'admin/offers' : 'admin/offers/${_o.id}', body));
    if (_picture != null) await api.upload('admin/offers/${saved.id}/picture', 'picture', _picture!.path);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirm(context, title: 'Delete "${_o!.title}"?', text: 'Customers stop seeing it at once.', action: 'Delete')) return;
    await api.delete('admin/offers/${_o.id}');
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _pickDay({required bool start}) async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
      initialDate: (start ? _starts : _ends) ?? now,
    );
    setState(() => start ? _starts = day : _ends = day);
  }

  @override
  Widget build(BuildContext context) {
    final styles = offerStyles[_kind];
    final needsLink = _kind == 'Product' || _kind == 'App';
    return Scaffold(
      appBar: AppBar(
        title: Text(_o == null ? 'New offer' : 'Change offer'),
        actions: [if (_o != null) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete)],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          DropdownButtonFormField<String>(
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'Kind'),
            items: [for (final e in offerKinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() {
              _kind = v!;
              _style = offerStyles[_kind]?.keys.first;
            }),
          ),
          if (styles != null) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: styles.containsKey(_style) ? _style : styles.keys.first,
              decoration: const InputDecoration(labelText: 'Shown as'),
              items: [for (final e in styles.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _style = v),
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _title,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Title'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a title.' : null,
          ),
          TextFormField(controller: _text, maxLength: 200, maxLines: 2, decoration: const InputDecoration(labelText: 'Text (optional)')),
          TextFormField(
            controller: _link,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(labelText: needsLink ? 'Link' : 'Link (optional)', hintText: 'https://'),
            validator: (v) {
              final link = (v ?? '').trim();
              if (link.isEmpty) return needsLink ? 'Paste the link.' : null;
              return link.startsWith('https://') ? null : 'The link must start with https://';
            },
          ),
          if (_kind == 'Product') ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _goesWith,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Goes with these clothes', hintText: 'saree, kurta, silk'),
            ),
            const Text('Customers who wash, scan or search for these see this first.', style: TextStyle(color: muted, fontSize: 13)),
          ],
          if (_kind == 'App' && _style == 'game') ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _goesWith,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'When to show it', hintText: 'waiting, washing, delivery'),
            ),
            const Text(
              'One game at a time shows on an order while the customer waits for pickup (waiting), while clothes are cleaned (washing) or on the way back (delivery). Leave empty for any of these.',
              style: TextStyle(color: muted, fontSize: 13),
            ),
          ],
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => _pickDay(start: true), child: Text(_starts == null ? 'From any day' : 'From ${DateFormat('d MMM y').format(_starts!)}'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: () => _pickDay(start: false), child: Text(_ends == null ? 'No end' : 'Until ${DateFormat('d MMM y').format(_ends!)}'))),
          ]),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show to customers'), value: _active, onChanged: (v) => setState(() => _active = v)),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.image_outlined),
            title: Text(_picture != null ? 'New picture chosen' : (_o?.picture != null ? 'Change picture' : 'Add a picture')),
            subtitle: const Text('JPEG, PNG or WebP under 2 MB'),
            onTap: () async {
              final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
              if (file != null) setState(() => _picture = file);
            },
          ),
          if (_kind == 'Product' || _kind == 'App')
            const Text('Affiliate and app links show to customers marked as sponsored.', style: TextStyle(color: muted, fontSize: 13)),
          const SizedBox(height: 16),
          BusyButton(label: 'Save', onPressed: _save),
        ]),
      ),
    );
  }
}
