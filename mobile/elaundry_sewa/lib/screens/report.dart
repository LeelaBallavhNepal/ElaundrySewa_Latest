import 'dart:math';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../app_config.dart';
import '../models.dart';
import '../photos.dart';
import '../state.dart';
import '../ui.dart';
import 'premium.dart';

enum ReportPeriod {
  week('7 days'),
  month('This month'),
  lastMonth('Last month'),
  year('This year');

  const ReportPeriod(this.label);
  final String label;

  (DateTime, DateTime) range(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (this) {
      week => (DateTime(now.year, now.month, now.day - 6), today),
      month => (DateTime(now.year, now.month), today),
      lastMonth => (DateTime(now.year, now.month - 1), DateTime(now.year, now.month, 0)),
      year => (DateTime(now.year), today),
    };
  }
}

/// The admin's report on everything, or a premium client's report on their own orders.
/// How customers and laundries reach the team: set by an admin in the app (Home, Support and ads), or at build time
/// with --dart-define=SUPPORT_EMAIL=... and SUPPORT_PHONE=...
String get supportEmail => appConfig.supportEmail;
String get supportPhone => appConfig.supportPhone;

/// Opens the phone's mail app (or dialler) to the support team; false when none is set up.
Future<bool> contactSupport() async {
  if (supportEmail.isNotEmpty) return launchUrl(Uri(scheme: 'mailto', path: supportEmail, query: 'subject=eLaundry Sewa help'));
  if (supportPhone.isNotEmpty) return launchUrl(Uri(scheme: 'tel', path: supportPhone));
  return false;
}

/// Reports for someone without Premium: what they would get, and the way to it.
class ReportsUpsell extends StatelessWidget {
  const ReportsUpsell({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    Widget feature(IconData icon, String label) => Expanded(
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: champagne.withValues(alpha: .18),
              border: Border.all(color: champagne.withValues(alpha: .6)),
            ),
            child: Icon(icon, color: brandYellow, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600, height: 1.25),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        TealCard(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: Column(
            children: [
              const Photo(Photos.reportGraphic, size: 190),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_rounded, color: brandYellow, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'Reports (Premium)',
                    style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 14.5, height: 1.4),
              ),
              const SizedBox(height: 18),
              IntrinsicHeight(
                child: Row(
                  children: [
                    feature(Icons.bar_chart_rounded, 'Order\nsummary'),
                    VerticalDivider(color: Colors.white.withValues(alpha: .2)),
                    feature(Icons.eco_outlined, 'Spend\nanalysis'),
                    VerticalDivider(color: Colors.white.withValues(alpha: .2)),
                    feature(Icons.event_note_rounded, 'Service\nhistory'),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PremiumScreen())),
                icon: const Icon(Icons.workspace_premium_outlined),
                label: const Text('Upgrade to Premium', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
        if (supportEmail.isNotEmpty || supportPhone.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            decoration: glassCard(radius: 16),
            child: MenuRow(icon: Icons.headset_mic_outlined, title: 'Contact support', onTap: contactSupport),
          ),
        ],
      ],
    );
  }
}

class ReportView extends StatefulWidget {
  const ReportView({super.key});

  @override
  State<ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<ReportView> {
  ReportPeriod _period = ReportPeriod.month;
  Json? _report;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final period = _period;
    final (from, to) = period.range(DateTime.now());
    final day = DateFormat('yyyy-MM-dd');
    final path = session.account!.role == 'admin' ? 'admin/report' : 'report';
    try {
      final report = await api.get('$path?from=${day.format(from)}&to=${day.format(to)}');
      // A slower answer for a period that is no longer selected is dropped.
      if (!mounted || period != _period) return;
      setState(() {
        _report = report;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted && period == _period) setState(() => _error = e);
    }
  }

  void _select(ReportPeriod p) {
    setState(() {
      _period = p;
      _report = null;
      _error = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_error?.status == 403) {
      return ReportsUpsell(message: _error!.message);
    }
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              for (final p in ReportPeriod.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: Text(p.label), selected: p == _period, onSelected: (_) => _select(p)),
                ),
            ],
          ),
        ),
        Expanded(
          child: _error != null
              ? ErrorNote(message: _error!.message, onRetry: _load)
              : _report == null
              ? const PageLoader()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ReportBody(_report!, role: session.account!.role),
                ),
        ),
      ],
    );
  }
}

class ReportBody extends StatelessWidget {
  const ReportBody(this.report, {super.key, required this.role});
  final Json report;
  final String role;

  @override
  Widget build(BuildContext context) {
    final r = report;
    num n(String key) => r[key] as num;
    final due = role == 'customer' ? 0 : n('due');
    final tiles = switch (role) {
      'admin' => [('Your income', rupees(n('income'))), ('Total sales', rupees(n('total')))],
      'servicer' => [('You earned', rupees(n('earnings'))), ('Total sales', rupees(n('total')))],
      _ => [('You spent', rupees(n('total'))), ('Pieces cleaned', '${n('pieces')}')],
    };
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _Tiles([...tiles, ('Delivered', '${n('delivered')}'), ('Cancelled', '${n('cancelled')}')]),
        ReportChart(
          title: role == 'servicer'
              ? 'Earnings'
              : role == 'admin'
              ? 'Sales'
              : 'Spending',
          byDay: r['byDay'],
          points: [for (final p in r['series']) (DateTime.parse(p['from']), (p['amount'] as num).toDouble(), p['orders'] as int)],
        ),
        if (role != 'customer')
          _Section('Where the money goes', [
            AmountRow('Clothes', n('clothes')),
            AmountRow('Delivery fees', n('deliveryFees')),
            AmountRow('Platform fees', n('platformFees')),
            if (n('discounts') > 0) AmountRow('Paid with coins', -n('discounts')),
            AmountRow('Total sales', n('total'), bold: true),
            const Divider(height: 20),
            AmountRow('Margin, from the clothes amount', n('margin')),
            AmountRow(role == 'admin' ? 'Laundries keep' : 'You keep', n('earnings')),
            if (due != 0)
              AmountRow(
                switch ((role, due > 0)) {
                  ('admin', true) => 'Laundries owe you',
                  ('admin', false) => 'You owe laundries',
                  (_, true) => 'You owe eLaundrySewa',
                  _ => 'eLaundrySewa owes you',
                },
                due.abs(),
                bold: true,
              ),
          ]),
        if (role == 'admin') ...[
          _Section('Laundries', [
            for (final l in r['laundries'])
              _Line(
                l['name'],
                '${_orders(l['orders'])} · ${(l['due'] as num) < 0 ? 'you owe' : 'owes you'} ${rupees((l['due'] as num).abs())}',
                rupees(l['total']),
              ),
          ]),
          _Section('Top customers', [for (final c in r['customers']) _Line(c['name'], _orders(c['orders']), rupees(c['total']))]),
        ],
        _Section('Most cleaned items', [for (final i in r['items']) _Line(i['name'], '${i['count']} pieces', rupees(i['amount']))]),
        const Text(
          'Counts orders by the day they were delivered.',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted, fontSize: 13),
        ),
      ],
    );
  }
}

String _orders(int n) => n == 1 ? '1 order' : '$n orders';

class _Tiles extends StatelessWidget {
  const _Tiles(this.tiles);
  final List<(String, String)> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Wrap(
      spacing: 12,
      children: [
        for (final (label, value) in tiles)
          SizedBox(
            width: (box.maxWidth - 12) / 2,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(color: muted)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        value,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.rows);
  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: ink),
          ),
          const SizedBox(height: 8),
          if (rows.isEmpty) const Text('Nothing in this period.', style: TextStyle(color: muted)),
          ...rows,
        ],
      ),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.name, this.detail, this.value);
  final String name, detail, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(fontWeight: FontWeight.w600, color: ink),
              ),
              Text(detail, style: const TextStyle(color: muted, fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w600, color: ink),
        ),
      ],
    ),
  );
}

/// One bar per day or month. Tapping or dragging across the bars shows each value.
class ReportChart extends StatefulWidget {
  const ReportChart({super.key, required this.title, required this.byDay, required this.points});
  final String title;
  final bool byDay;
  final List<(DateTime, double, int)> points;

  @override
  State<ReportChart> createState() => _ReportChartState();
}

class _ReportChartState extends State<ReportChart> {
  static const _height = 140.0;
  int? _selected;

  String _name(DateTime d) => DateFormat(widget.byDay ? 'd MMM' : 'MMM yyyy').format(d);

  @override
  void didUpdateWidget(ReportChart old) {
    super.didUpdateWidget(old);
    if (old.points.length != widget.points.length) _selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final top = points.fold(0.0, (m, p) => max(m, p.$2));
    final shown = _selected == null ? null : points[_selected!];
    const small = TextStyle(color: muted, fontSize: 12);
    return _Section('${widget.title} per ${widget.byDay ? 'day' : 'month'}', [
      if (top > 0) ...[
        Text(
          shown == null ? 'Tap a bar to see its value. Highest: ${rupees(top)}' : '${_name(shown.$1)}: ${rupees(shown.$2)}, ${_orders(shown.$3)}',
          style: TextStyle(color: shown == null ? muted : ink, fontWeight: shown == null ? FontWeight.w400 : FontWeight.w700),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            void pick(Offset at) => setState(() => _selected = (at.dx / box.maxWidth * points.length).floor().clamp(0, points.length - 1));
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => pick(d.localPosition),
              onHorizontalDragUpdate: (d) => pick(d.localPosition),
              // Screen readers get the same values from the list below.
              child: ExcludeSemantics(
                child: Container(
                  height: _height,
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: Color(0xFFC9D6E3))),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (i, p) in points.indexed)
                        Expanded(
                          child: Center(
                            heightFactor: 1,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 24),
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              // A small amount next to a large one still shows as a sliver.
                              height: p.$2 <= 0 ? 0 : max(3, p.$2 / top * (_height - 1)),
                              decoration: BoxDecoration(
                                color: _selected == null || _selected == i ? brandBlue : brandBlue.withValues(alpha: .35),
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(_name(points.first.$1), style: small),
            if (points.length > 1) Text(_name(points.last.$1), style: small),
          ],
        ),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Show as a list', style: TextStyle(fontSize: 14)),
            children: [
              for (final p in points.reversed)
                if (p.$3 > 0) _Line(_name(p.$1), _orders(p.$3), rupees(p.$2)),
            ],
          ),
        ),
      ],
    ]);
  }
}
