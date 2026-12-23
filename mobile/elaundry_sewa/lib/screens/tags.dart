import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';

/// Labels on A4, three across. One label per piece, each with its own QR code.
Future<Uint8List> tagSheet(Order order) async {
  // The PDF's built-in font only has Latin letters. The number and code still identify the piece.
  String latin(String s) => s.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(10 * PdfPageFormat.mm),
      build: (_) => [
        pw.Wrap(
          spacing: 2 * PdfPageFormat.mm,
          runSpacing: 2 * PdfPageFormat.mm,
          children: [
            for (final t in order.tags)
              pw.Container(
                width: 62 * PdfPageFormat.mm,
                height: 34 * PdfPageFormat.mm,
                padding: const pw.EdgeInsets.all(3 * PdfPageFormat.mm),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey500, width: .5)),
                child: pw.Row(
                  children: [
                    pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: t.code, width: 27 * PdfPageFormat.mm, height: 27 * PdfPageFormat.mm),
                    pw.SizedBox(width: 3 * PdfPageFormat.mm),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        mainAxisAlignment: pw.MainAxisAlignment.center,
                        children: [
                          pw.Text('${t.number} of ${order.tags.length}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                          pw.Text(latin(t.item), maxLines: 2, style: const pw.TextStyle(fontSize: 8)),
                          pw.SizedBox(height: 3),
                          pw.Text(order.number, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                          pw.Text(t.code, style: const pw.TextStyle(fontSize: 8)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}

/// Opens the phone's print dialog for a job's tag sheet.
Future<void> printTags(BuildContext context, Order job) async {
  try {
    await Printing.layoutPdf(name: 'Tags ${job.number}', onLayout: (_) => tagSheet(job));
  } on PlatformException {
    if (context.mounted) showMessage(context, "Printing isn't available on this phone.");
  }
}

/// The tags of one job: make them, print them, and see which pieces are scanned in this step.
class TagsCard extends StatelessWidget {
  const TagsCard({super.key, required this.job, required this.onChanged});
  final Order job;
  final ValueChanged<Order> onChanged;

  Future<void> _print(BuildContext context, Order job) => printTags(context, job);

  @override
  Widget build(BuildContext context) {
    final scanned = job.tags.where((t) => t.scanned).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('QR tags', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 4),
            if (job.tags.isEmpty) ...[
              Text(
                job.status == 'PickedUp' || job.status == 'ForPickup'
                    ? 'Needed before cleaning: put a tag on each piece, then scan them at every step so nothing gets lost.'
                    : 'Put a tag on each piece, then scan them at every step so nothing gets lost.',
                style: TextStyle(color: job.status == 'PickedUp' ? deepGold : muted, fontWeight: job.status == 'PickedUp' ? FontWeight.w600 : null),
              ),
              const SizedBox(height: 12),
              BusyButton(
                label: 'Make ${job.pieces} ${job.pieces == 1 ? 'tag' : 'tags'}',
                icon: Icons.qr_code_2_rounded,
                onPressed: () async {
                  final tagged = Order.fromJson(await api.post('jobs/${job.id}/tags'));
                  onChanged(tagged);
                  if (context.mounted) await _print(context, tagged);
                },
              ),
            ] else ...[
              Text('$scanned of ${job.tags.length} scanned in this step', style: const TextStyle(color: muted)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(onPressed: () => _print(context, job), icon: const Icon(Icons.print_outlined), label: const Text('Print')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TagScanScreen(job: job, onChanged: onChanged),
                          ),
                        );
                      },
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Scan'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Checks off each piece of a job as its tag is scanned.
class TagScanScreen extends StatefulWidget {
  const TagScanScreen({super.key, required this.job, required this.onChanged});
  final Order job;
  final ValueChanged<Order> onChanged;

  @override
  State<TagScanScreen> createState() => _TagScanScreenState();
}

class _TagScanScreenState extends State<TagScanScreen> {
  late Order _job = widget.job;

  Future<String?> _scan(String code) async {
    final known = _job.tags.where((t) => t.code == code).firstOrNull;
    if (known != null && known.scanned) return '${known.number}. ${known.item} is already scanned';
    final job = Order.fromJson(await api.post('jobs/${_job.id}/scan', {'code': code}));
    if (!mounted) return null;
    setState(() => _job = job);
    widget.onChanged(job);
    final tag = job.tags.firstWhere((t) => t.code == code);
    return '${tag.number}. ${tag.item} scanned';
  }

  @override
  Widget build(BuildContext context) {
    final left = _job.tags.where((t) => !t.scanned).length;
    return Scaffold(
      appBar: PartnerAppBar(title: left == 0 ? 'All pieces scanned' : '$left left to scan'),
      body: SafeArea(
        child: Column(
          children: [
            CodeScanner(onCode: _scan),
            Expanded(
              child: ListView(
                children: [
                  for (final t in _job.tags)
                    ListTile(
                      dense: true,
                      leading: Icon(t.scanned ? Icons.check_circle_rounded : Icons.circle_outlined, color: t.scanned ? brandTeal : const Color(0xFFB4C2D0)),
                      title: Text('${t.number}. ${t.item}', style: const TextStyle(fontSize: 15)),
                      trailing: Text(t.code, style: const TextStyle(color: muted)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Adds clothes that still carry a tag from an earlier order.
class AddByTagScreen extends StatelessWidget {
  const AddByTagScreen({super.key, required this.onCode});
  final Future<String> Function(String code) onCode;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PartnerAppBar(title: 'Scan tags'),
    body: SafeArea(
      child: Column(
        children: [
          CodeScanner(onCode: onCode),
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'Scan the QR tag on each piece, one after another.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted),
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Finds the job a loose piece belongs to. Pops the [Order].
class FindByTagScreen extends StatelessWidget {
  const FindByTagScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PartnerAppBar(title: 'Find a piece'),
    body: SafeArea(
      child: Column(
        children: [
          CodeScanner(
            height: 380,
            hint: 'Scan the garment QR to find a piece',
            onCode: (code) async {
              final job = Order.fromJson(await api.get('jobs/tag/$code'));
              if (context.mounted) Navigator.pop(context, job);
              return null;
            },
          ),
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'Scan the tag on a piece of clothing to open its order.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Camera, plus a field for typing the printed code when a label is damaged or there is no camera.
class CodeScanner extends StatefulWidget {
  const CodeScanner({super.key, required this.onCode, this.height = 250, this.hint = 'Scan the garment QR tag'});

  /// How tall the camera is, and the line over it.
  final double height;
  final String hint;

  /// Returns what to tell the user. Throws an [ApiException] when the code is refused.
  final Future<String?> Function(String code) onCode;

  static final _valid = RegExp(r'^[A-Z0-9]{8}$');
  static String clean(String s) => s.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  @override
  State<CodeScanner> createState() => _CodeScannerState();
}

class _CodeScannerState extends State<CodeScanner> {
  final _typed = TextEditingController();
  final _camera = MobileScannerController();
  String? _message, _last;
  DateTime _lastAt = DateTime(0);
  bool _busy = false, _bad = false;

  @override
  void dispose() {
    _typed.dispose();
    _camera.dispose();
    super.dispose();
  }

  void _seen(BarcodeCapture capture) {
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      // The camera reports a label many times while it is in view.
      if (raw == _last && DateTime.now().difference(_lastAt) < const Duration(seconds: 3)) {
        _lastAt = DateTime.now();
        continue;
      }
      if (_busy) return;
      _last = raw;
      _lastAt = DateTime.now();
      _use(raw);
      return;
    }
  }

  Future<void> _use(String raw) async {
    final code = CodeScanner.clean(raw);
    if (_busy || code.isEmpty) return;
    if (!CodeScanner._valid.hasMatch(code)) {
      setState(() {
        _message = "That isn't an eLaundrySewa tag.";
        _bad = true;
      });
      return;
    }
    setState(() => _busy = true);
    String? message;
    var bad = false;
    try {
      message = await widget.onCode(code);
      _typed.clear();
      HapticFeedback.mediumImpact();
    } on ApiException catch (e) {
      message = e.message;
      bad = true;
      HapticFeedback.heavyImpact();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
      _bad = bad;
    });
  }

  Future<void> _useTyped() async {
    await _use(_typed.text);
    // Select a refused code, so typing replaces it.
    if (mounted && _bad) _typed.selection = TextSelection(baseOffset: 0, extentOffset: _typed.text.length);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: widget.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _camera,
                  onDetect: _seen,
                  errorBuilder: (context, error) => Container(
                    color: navy,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      error.errorCode == MobileScannerErrorCode.permissionDenied
                          ? 'Allow camera access in your phone settings to scan, or type the code below.'
                          : "The camera isn't available. Type the code below.",
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
                // Where to hold the label.
                const IgnorePointer(
                  child: Center(
                    child: SizedBox.square(dimension: 190, child: CustomPaint(painter: _ScanFrame())),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: navy.withValues(alpha: .65),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withValues(alpha: .25)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 17),
                          const SizedBox(width: 6),
                          Text(
                            widget.hint,
                            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: ValueListenableBuilder(
                      valueListenable: _camera,
                      builder: (context, state, _) => state.torchState == TorchState.unavailable
                          ? const SizedBox.shrink()
                          : IconButton.filled(
                              tooltip: state.torchState == TorchState.on ? 'Turn the light off' : 'Turn the light on',
                              style: IconButton.styleFrom(
                                backgroundColor: navy.withValues(alpha: .7),
                                foregroundColor: Colors.white,
                                fixedSize: const Size.square(52),
                              ),
                              onPressed: _camera.toggleTorch,
                              icon: Icon(state.torchState == TorchState.on ? Icons.flashlight_off_rounded : Icons.flashlight_on_rounded),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      if (_message != null)
        Semantics(
          liveRegion: true,
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _bad ? const Color(0xFFFBE3E1) : const Color(0xFFE3F4EA), borderRadius: BorderRadius.circular(14)),
            child: Text(
              _message!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: TextField(
          controller: _typed,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          onEditingComplete: _useTyped,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.keyboard_outlined),
            labelText: 'Enter code manually',
            suffixIcon: _busy
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : IconButton(tooltip: 'Use this code', icon: const Icon(Icons.arrow_forward_rounded), onPressed: _useTyped),
          ),
        ),
      ),
    ],
  );
}

/// Four green corners around where the label goes.
class _ScanFrame extends CustomPainter {
  const _ScanFrame();

  @override
  void paint(Canvas canvas, Size size) {
    const arm = 34.0, r = 16.0;
    final paint = Paint()
      ..color = const Color(0xFF4ADE80)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final glow = Paint()
      ..color = const Color(0x664ADE80)
      ..strokeWidth = 10
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final w = size.width, h = size.height;
    final corners = Path()
      ..moveTo(0, arm)
      ..lineTo(0, r)
      ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
      ..lineTo(arm, 0)
      ..moveTo(w - arm, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: const Radius.circular(r))
      ..lineTo(w, arm)
      ..moveTo(w, h - arm)
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: const Radius.circular(r))
      ..lineTo(w - arm, h)
      ..moveTo(arm, h)
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))
      ..lineTo(0, h - arm);
    canvas
      ..drawPath(corners, glow)
      ..drawPath(corners, paint);
  }

  @override
  bool shouldRepaint(_ScanFrame old) => false;
}
