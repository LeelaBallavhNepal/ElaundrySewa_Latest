import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:io';

import '../api.dart';
import '../models.dart';
import '../photos.dart';
import '../state.dart';
import '../ui.dart';
import 'my_orders.dart' show OrderThumb;

/// A customer's report of something wrong with an order, as every side sees it.
class ProblemReport {
  ProblemReport.fromJson(Json j)
    : id = j['id'],
      orderId = j['orderId'],
      order = j['order'],
      shop = j['shop'],
      type = j['type'],
      typeName = j['typeName'],
      status = j['status'],
      note = j['note'],
      items = List<String>.from(j['items'] ?? const []),
      resolution = j['resolution'],
      createdAt = _utc(j['createdAt']),
      updatedAt = _utc(j['updatedAt']),
      photos = List<String>.from(j['photos'] ?? const []),
      messages = [for (final m in j['messages'] ?? const []) ProblemMessage.fromJson(m)],
      customerName = j['customer']?['name'],
      customerPhone = j['customer']?['phone'];

  final String id, orderId, order, type, typeName, status, note;
  final String? shop, resolution, customerName, customerPhone;
  final List<String> items, photos;
  final List<ProblemMessage> messages;
  final DateTime createdAt, updatedAt;

  bool get closed => status == 'Resolved' || status == 'Rejected';
  String photoPath(String photoId) => 'problems/$id/photos/$photoId';

  /// Times saved on the server are in UTC, sometimes written without the Z.
  static DateTime _utc(String s) => DateTime.parse(s.endsWith('Z') || s.contains('+') ? s : '${s}Z').toLocal();
}

class ProblemMessage {
  ProblemMessage.fromJson(Json j) : role = j['role'], text = j['text'], at = ProblemReport._utc(j['at']);

  /// customer, laundry or admin.
  final String role, text;
  final DateTime at;
}

/// The kinds of problem a customer can pick, with the server's names.
const problemTypes = <(String, String, IconData)>[
  ('Damaged', 'Damaged', Icons.content_cut_rounded),
  ('Missing', 'Missing item', Icons.search_off_rounded),
  ('NotClean', 'Not cleaned properly', Icons.water_drop_outlined),
  ('Late', 'Late', Icons.schedule_rounded),
  ('WrongCharge', 'Wrong charge', Icons.receipt_long_outlined),
  ('Other', 'Something else', Icons.help_outline_rounded),
];

String problemStatusName(String status) => switch (status) {
  'InReview' => 'In review',
  _ => status,
};

/// A small coloured label for a report's status.
class ProblemStatusPill extends StatelessWidget {
  const ProblemStatusPill(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      'Open' => (const Color(0xFFFDECEC), const Color(0xFFB3261E)),
      'InReview' => (const Color(0xFFFFF4DC), const Color(0xFF8A5A00)),
      'Resolved' => (const Color(0xFFE6F5EC), const Color(0xFF1A7A45)),
      _ => (const Color(0xFFEEEFF2), const Color(0xFF4A5363)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        problemStatusName(status),
        style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 12),
      ),
    );
  }
}

/// On the customer's order: their reports, and a way to report a new problem when the order allows one.
class ProblemsSection extends StatefulWidget {
  const ProblemsSection({super.key, required this.order});
  final Order order;

  @override
  State<ProblemsSection> createState() => _ProblemsSectionState();
}

class _ProblemsSectionState extends State<ProblemsSection> {
  List<ProblemReport> _reports = const [];
  bool _canReport = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ProblemsSection old) {
    super.didUpdateWidget(old);
    if (old.order.status != widget.order.status) _load();
  }

  Future<void> _load() async {
    try {
      final data = await api.get('orders/${widget.order.id}/problems');
      if (!mounted) return;
      setState(() {
        _canReport = data['canReport'];
        _reports = [for (final r in data['reports']) ProblemReport.fromJson(r)];
      });
    } on ApiException {
      // The order still shows; reports come back on the next refresh.
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_reports.isEmpty && !_canReport) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in _reports)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const Icon(Icons.report_problem_outlined, color: deepGold),
              title: Row(
                children: [
                  Flexible(
                    child: Text(r.typeName, style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 8),
                  ProblemStatusPill(r.status),
                ],
              ),
              subtitle: Text(r.resolution ?? r.note, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _open(ProblemScreen(report: r)),
            ),
          ),
        if (_canReport)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.report_problem_outlined),
              label: const Text('Report a problem'),
              onPressed: () => _open(ReportProblemScreen(order: widget.order)),
            ),
          ),
      ],
    );
  }
}

/// The customer says what went wrong, which items, and adds photos.
class ReportProblemScreen extends StatefulWidget {
  const ReportProblemScreen({super.key, required this.order});
  final Order order;

  @override
  State<ReportProblemScreen> createState() => _ReportProblemScreenState();
}

class _ReportProblemScreenState extends State<ReportProblemScreen> {
  static const mostPhotos = 4;
  final _form = GlobalKey<FormState>();
  final _note = TextEditingController();
  String? _type;
  final _items = <String>{};
  final _photos = <String>[];
  bool _typeMissing = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _addPhoto() async {
    final photo = await pickProblemPhoto(context);
    if (photo != null && mounted) setState(() => _photos.add(photo));
  }

  Future<void> _send() async {
    setState(() => _typeMissing = _type == null);
    if (!_form.currentState!.validate() || _type == null) return;
    FocusScope.of(context).unfocus();
    final report = ProblemReport.fromJson(
      await api.post('orders/${widget.order.id}/problems', {'type': _type, 'note': _note.text.trim(), 'items': _items.toList()}),
    );
    var failed = 0;
    for (final p in _photos) {
      try {
        await api.upload('problems/${report.id}/photos', 'photo', p);
      } on ApiException {
        failed++;
      }
    }
    if (!mounted) return;
    showMessage(
      context,
      failed == 0
          ? 'Report sent. We\'ll let you know when there\'s news.'
          : 'Report sent, but $failed photo${failed == 1 ? '' : 's'} didn\'t upload. Open the report to add them again.',
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final names = {for (final i in o.items) i.name}.toList();
    return Scaffold(
      backgroundColor: pageGrey,
      appBar: AppBar(title: const Text('Report a problem'), backgroundColor: pageGrey),
      body: SafeArea(
        child: Form(
          key: _form,
          // Every field stays built, so the form checks the note even when it is scrolled out of view.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The order this is about.
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: glassCard(radius: 18),
                  child: Row(
                    children: [
                      OrderThumb(o, size: 54),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Order #${o.number}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: ink),
                            ),
                            Text(
                              [?o.shop, if (o.history['Completed'] case final done?) 'Delivered ${DateFormat('EEE, d MMM, h:mm a').format(done)}'].join(' · '),
                              style: const TextStyle(color: muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        rupees(o.amount),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5, color: ink),
                      ),
                    ],
                  ),
                ),
                const SectionTitle('What went wrong?'),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 3.9,
                  children: [
                    for (final (id, label, icon) in problemTypes)
                      Semantics(
                        button: true,
                        selected: _type == id,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() {
                            _type = id;
                            _typeMissing = false;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: _type == id ? const Color(0xFFE6F3F1) : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _type == id ? deepTeal : hairline, width: _type == id ? 1.6 : 1),
                            ),
                            child: Row(
                              children: [
                                Icon(icon, size: 19, color: _type == id ? deepTeal : deepGold),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 13, fontWeight: _type == id ? FontWeight.w800 : FontWeight.w600, color: ink),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (_typeMissing)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Choose what went wrong', style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
                  ),
                if (names.isNotEmpty) ...[
                  const SectionTitle('Affected garment(s)'),
                  SizedBox(
                    height: 112,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final name in names)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Semantics(
                              button: true,
                              selected: _items.contains(name),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => setState(() => _items.contains(name) ? _items.remove(name) : _items.add(name)),
                                child: Container(
                                  width: 84,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: _items.contains(name) ? deepTeal : hairline, width: _items.contains(name) ? 1.8 : 1),
                                  ),
                                  child: Stack(
                                    children: [
                                      Column(
                                        children: [
                                          const SizedBox(height: 8),
                                          ItemPhoto(name, size: 58),
                                          const SizedBox(height: 4),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 4),
                                            child: Text(
                                              name,
                                              maxLines: 2,
                                              textAlign: TextAlign.center,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ink, height: 1.15),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Positioned(
                                        right: 5,
                                        top: 5,
                                        child: Icon(
                                          _items.contains(name) ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                          size: 20,
                                          color: _items.contains(name) ? const Color(0xFF16A34A) : const Color(0xFFB8C2CE),
                                        ),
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
                ],
                const SectionTitle('Tell us what happened'),
                TextFormField(
                  controller: _note,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'For example: the left sleeve of the blue shirt came back torn.'),
                  validator: (v) => v!.trim().length < 5 ? 'Tell us a little more' : null,
                ),
                SectionTitle('Photos (${_photos.length} of $mostPhotos)'),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (i, p) in _photos.indexed)
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(File(p), width: 84, height: 84, fit: BoxFit.cover),
                          ),
                          Positioned(
                            right: -10,
                            top: -10,
                            child: IconButton.filledTonal(
                              tooltip: 'Remove photo ${i + 1}',
                              iconSize: 16,
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() => _photos.removeAt(i)),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ),
                        ],
                      ),
                    if (_photos.length < mostPhotos)
                      SizedBox(
                        width: 84,
                        height: 84,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _addPhoto,
                          child: const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.add_a_photo_outlined),
                              Text('Add', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  '${o.shop ?? 'Your laundry'} and eLaundrySewa will see this. If something is owed to you, it is agreed with you and written on the report.',
                  style: const TextStyle(color: muted, fontSize: 12.5),
                ),
                const SizedBox(height: 16),
                BusyButton(label: 'Send report', onPressed: _send),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A photo from the camera or gallery, made small enough to send. Null when they cancel.
Future<String?> pickProblemPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(sheet, ImageSource.camera)),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(sheet, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;
  try {
    return (await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 80))?.path;
  } on PlatformException {
    if (context.mounted) showMessage(context, 'Allow camera and photo access in your phone settings to add a photo.');
    return null;
  }
}

/// A report photo. Only the customer, the laundry and admins may load it, so it is fetched with the sign-in.
class ProblemPhotoView extends StatelessWidget {
  const ProblemPhotoView({super.key, required this.path, this.size, this.fit = BoxFit.cover});
  final String path;
  final double? size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.network(
    api.url(path),
    headers: api.authHeaders,
    width: size,
    height: size,
    fit: fit,
    errorBuilder: (_, _, _) => SizedBox(
      width: size,
      height: size,
      child: const Icon(Icons.broken_image_outlined, color: muted),
    ),
  );
}

/// One report: what was reported, photos, the conversation, and for the laundry and admins, its status.
class ProblemScreen extends StatefulWidget {
  const ProblemScreen({super.key, required this.report, this.staffBase});
  final ProblemReport report;

  /// shop/problems for the laundry, admin/problems for admins, null for the customer.
  final String? staffBase;

  @override
  State<ProblemScreen> createState() => _ProblemScreenState();
}

class _ProblemScreenState extends State<ProblemScreen> {
  late ProblemReport _r = widget.report;
  final _reply = TextEditingController();
  bool get _staff => widget.staffBase != null;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final List<dynamic> found;
      if (_staff) {
        found = [...await api.get(widget.staffBase!), ...await api.get('${widget.staffBase}?show=closed')];
      } else {
        found = (await api.get('orders/${_r.orderId}/problems'))['reports'];
      }
      final me = found.cast<Json>().where((r) => r['id'] == _r.id);
      if (mounted && me.isNotEmpty) setState(() => _r = ProblemReport.fromJson(me.first));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty) return;
    final path = _staff ? '${widget.staffBase}/${_r.id}/messages' : 'problems/${_r.id}/messages';
    final r = ProblemReport.fromJson(await api.post(path, {'text': text}));
    if (!mounted) return;
    _reply.clear();
    FocusScope.of(context).unfocus();
    setState(() => _r = r);
  }

  Future<void> _addPhoto() async {
    final photo = await pickProblemPhoto(context);
    if (photo == null) return;
    try {
      final r = ProblemReport.fromJson(await api.upload('problems/${_r.id}/photos', 'photo', photo));
      if (mounted) setState(() => _r = r);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _move(String to) async {
    // Otherwise the reply box takes the focus back, and the keyboard opens, when the dialog closes.
    FocusScope.of(context).unfocus();
    String? resolution;
    if (to == 'Resolved' || to == 'Rejected') {
      resolution = await showDialog<String>(
        context: context,
        builder: (_) => _ResolutionDialog(to: to, text: _r.resolution),
      );
      if (resolution == null) return;
    }
    try {
      final r = ProblemReport.fromJson(await api.post('${widget.staffBase}/${_r.id}/status', {'from': _r.status, 'to': to, 'resolution': ?resolution}));
      if (!mounted) return;
      setState(() => _r = r);
      showMessage(context, 'Marked ${problemStatusName(to).toLowerCase()}. The customer is told.');
    } on ApiException catch (e) {
      if (!mounted) return;
      showMessage(context, e.message);
      if (e.status == 409) _refresh();
    }
  }

  void _openPhoto(String id) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: InteractiveViewer(
          child: Center(
            child: ProblemPhotoView(path: _r.photoPath(id), fit: BoxFit.contain),
          ),
        ),
      ),
    ),
  );

  String _who(String role) => switch (role) {
    'customer' => _staff ? (_r.customerName ?? 'Customer') : 'You',
    'laundry' => widget.staffBase == 'shop/problems' ? 'You' : (_r.shop ?? 'Laundry'),
    _ => widget.staffBase == 'admin/problems' ? 'You (eLaundrySewa)' : 'eLaundrySewa',
  };

  bool _mine(String role) => switch (widget.staffBase) {
    null => role == 'customer',
    'shop/problems' => role == 'laundry',
    _ => role == 'admin',
  };

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final when = DateFormat('d MMM, h:mm a');
    return Scaffold(
      appBar: AppBar(title: Text('Report on ${r.order}')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.typeName,
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink),
                          ),
                        ),
                        ProblemStatusPill(r.status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Reported ${when.format(r.createdAt)}${r.shop == null ? '' : ' · ${r.shop}'}', style: const TextStyle(color: muted)),
                    if (_staff && r.customerName != null) ...[
                      const SizedBox(height: 4),
                      SelectableText(
                        '${r.customerName}${r.customerPhone == null ? '' : ' · ${r.customerPhone}'}',
                        style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
                      ),
                    ],
                    if (r.resolution != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: r.status == 'Rejected' ? const Color(0xFFEEEFF2) : const Color(0xFFE6F5EC),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'WHAT WAS DECIDED',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: muted),
                            ),
                            const SizedBox(height: 4),
                            Text(r.resolution!, style: const TextStyle(color: ink, height: 1.35)),
                          ],
                        ),
                      ),
                    ],
                    const SectionTitle('What happened'),
                    if (r.items.isNotEmpty) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [for (final i in r.items) Chip(label: Text(i), visualDensity: VisualDensity.compact)],
                      ),
                      const SizedBox(height: 8),
                    ],
                    Text(r.note, style: const TextStyle(color: ink, height: 1.4)),
                    if (r.photos.isNotEmpty || (!_staff && !r.closed)) ...[
                      SectionTitle('Photos (${r.photos.length})'),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final (i, id) in r.photos.indexed)
                            Semantics(
                              button: true,
                              label: 'Photo ${i + 1}, open',
                              child: InkWell(
                                onTap: () => _openPhoto(id),
                                borderRadius: BorderRadius.circular(12),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: ProblemPhotoView(path: r.photoPath(id), size: 84),
                                ),
                              ),
                            ),
                          if (!_staff && !r.closed && r.photos.length < 4)
                            SizedBox(
                              width: 84,
                              height: 84,
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: _addPhoto,
                                child: const Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.add_a_photo_outlined),
                                    Text('Add', style: TextStyle(fontSize: 12)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (_staff) ...[
                      const SectionTitle('Status'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (r.status == 'Open') OutlinedButton(onPressed: () => _move('InReview'), child: const Text('Mark in review')),
                          if (!r.closed) ...[
                            FilledButton(onPressed: () => _move('Resolved'), child: const Text('Resolve')),
                            OutlinedButton(onPressed: () => _move('Rejected'), child: const Text('Reject')),
                          ] else
                            OutlinedButton(onPressed: () => _move('Open'), child: const Text('Reopen')),
                        ],
                      ),
                    ],
                    const SectionTitle('Messages'),
                    if (r.messages.isEmpty)
                      Text(
                        _staff
                            ? 'No messages yet. Reply to let the customer know what happens next.'
                            : 'No replies yet. We\'ll let you know when there\'s news.',
                        style: const TextStyle(color: muted),
                      ),
                    for (final m in r.messages) _bubble(m, when),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, -2))],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reply,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Write a reply', counterText: '', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _SendButton(onPressed: _send),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(ProblemMessage m, DateFormat when) {
    final mine = _mine(m.role);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(color: mine ? const Color(0xFFE8EEF9) : const Color(0xFFF3F1EC), borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_who(m.role)} · ${when.format(m.at)}',
              style: const TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(m.text, style: const TextStyle(color: ink, height: 1.35)),
          ],
        ),
      ),
    );
  }
}

/// Sends a reply, showing it is busy and any refusal.
class _SendButton extends StatefulWidget {
  const _SendButton({required this.onPressed});
  final Future<void> Function() onPressed;

  @override
  State<_SendButton> createState() => _SendButtonState();
}

class _SendButtonState extends State<_SendButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: 'Send reply',
    onPressed: _busy ? null : _run,
    icon: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
  );
}

/// Asks what was decided before a report is closed. The app moves no money: any refund is arranged by people and noted here.
class _ResolutionDialog extends StatefulWidget {
  const _ResolutionDialog({required this.to, this.text});
  final String to;
  final String? text;

  @override
  State<_ResolutionDialog> createState() => _ResolutionDialogState();
}

class _ResolutionDialogState extends State<_ResolutionDialog> {
  late final _text = TextEditingController(text: widget.text);
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.to == 'Resolved' ? 'Resolve this report' : 'Reject this report'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.to == 'Resolved'
                ? 'Tell the customer what was done, and any refund or compensation agreed. The app does not move money.'
                : 'Tell the customer why. They see this on their order.',
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _text,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'What was decided'),
            validator: (v) => v!.trim().isEmpty ? 'Write what was decided' : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) Navigator.pop(context, _text.text.trim());
        },
        child: Text(widget.to == 'Resolved' ? 'Resolve' : 'Reject'),
      ),
    ],
  );
}

/// For the laundry (shop/problems) and admins (admin/problems): open reports first, and the closed ones.
class ProblemsListScreen extends StatefulWidget {
  const ProblemsListScreen({super.key, required this.base});
  final String base;

  @override
  State<ProblemsListScreen> createState() => _ProblemsListScreenState();
}

class _ProblemsListScreenState extends State<ProblemsListScreen> {
  bool _closed = false;
  List<ProblemReport>? _reports;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final list = await api.get(_closed ? '${widget.base}?show=closed' : widget.base);
      if (mounted) setState(() => _reports = [for (final r in list) ProblemReport.fromJson(r)]);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(ProblemReport r) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProblemScreen(report: r, staffBase: widget.base),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final reports = _reports;
    final partner = widget.base == 'shop/problems';
    return Scaffold(
      appBar: partner ? const PartnerAppBar(title: 'Reported problems') : AppBar(title: const Text('Reported problems')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: TabSwitch(
              labels: const ['Open', 'Closed'],
              selected: _closed ? 1 : 0,
              onSelected: (i) {
                setState(() {
                  _closed = i == 1;
                  _reports = null;
                });
                _load();
              },
            ),
          ),
          Expanded(
            child: _error != null
                ? ErrorNote(message: _error!, onRetry: _load)
                : reports == null
                ? const PageLoader()
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                      children: [
                        if (reports.isEmpty)
                          EmptyNote(
                            icon: Icons.verified_outlined,
                            title: _closed ? 'No closed reports yet' : 'No open problems',
                            detail: _closed ? null : 'Nice work!',
                          ),
                        for (final r in reports) ProblemCard(report: r, showShop: widget.base == 'admin/problems', onTap: () => _open(r)),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// How long a laundry has to answer a report, from when it was made.
const problemResponseHours = int.fromEnvironment('PROBLEM_RESPONSE_HOURS', defaultValue: 24);

/// A report in a list: the order and its status, who reported it and when, the time left to answer, and the issue with its first photo.
class ProblemCard extends StatelessWidget {
  const ProblemCard({super.key, required this.report, required this.onTap, this.showShop = false});
  final ProblemReport report;
  final VoidCallback onTap;
  final bool showShop;

  static String _left(Duration d) => d.inHours > 0 ? '${d.inHours}h ${d.inMinutes % 60}m' : '${d.inMinutes}m';

  Widget _line(IconData icon, Widget text) => Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      children: [
        Icon(icon, size: 16, color: muted),
        const SizedBox(width: 6),
        Expanded(child: text),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = report;
    final left = r.createdAt.add(const Duration(hours: problemResponseHours)).difference(DateTime.now());
    const red = Color(0xFFDC2626);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: glassCard(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '#${r.order}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ink),
                    ),
                  ),
                  ProblemStatusPill(r.status),
                  const Icon(Icons.chevron_right_rounded, color: ink),
                ],
              ),
              if (r.customerName != null || (showShop && r.shop != null))
                _line(
                  Icons.person_outline_rounded,
                  Text(
                    [?r.customerName, if (showShop) ?r.shop].join(' · '),
                    style: const TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                ),
              _line(
                Icons.event_outlined,
                Text('Reported: ${DateFormat('EEE, d MMM, h:mm a').format(r.createdAt)}', style: const TextStyle(color: Color(0xFF3B4656), fontSize: 12.5)),
              ),
              if (!r.closed)
                _line(
                  Icons.schedule_rounded,
                  Text(
                    left.isNegative ? 'Response overdue by ${_left(-left)}' : 'Respond within: ${_left(left)}',
                    style: const TextStyle(color: red, fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F8FB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: hairline),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (r.photos.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: ProblemPhotoView(path: r.photoPath(r.photos.first), size: 72),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Issue', style: TextStyle(color: muted, fontSize: 11.5)),
                          Text(
                            r.typeName,
                            style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            r.note,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFF3B4656), fontSize: 12.5, height: 1.3),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
