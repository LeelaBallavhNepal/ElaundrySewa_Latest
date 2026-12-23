import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../art.dart';
import '../notifications.dart';
import '../photos.dart';
import '../ui.dart';

/// The 3D picture that stands for a notification, from the emoji its title ends with.
Art noteArt(AppNote n) {
  final t = n.title;
  bool has(String s) => t.contains(s);
  if (n.isOffer) return t.contains('🧣') ? Art.scarf : Art.gift;
  if (has('🧺')) return Art.basket;
  if (has('🛵')) return Art.truck;
  if (has('✅')) return Art.check;
  if (has('🫧')) return Art.bubbles;
  if (has('✨')) return Art.sparkles;
  if (has('🌸')) return Art.party;
  if (has('👕')) return Art.tshirt;
  if (has('⭐')) return Art.star;
  if (has('🪫')) return Art.moneyBag;
  if (has('🏪')) return Art.label;
  if (has('🔔') || has('⚡')) return Art.package;
  if (has('cancelled')) return Art.calendar;
  return Art.package;
}

/// The photo for a notification, when one fits better than the 3D art: delivered clothes, coins, offers, the van.
String? notePhoto(AppNote n) {
  final t = n.title.toLowerCase();
  if (n.isOffer) return Photos.discountTag;
  if (t.contains('coin')) return Photos.coins;
  if (t.contains('problem') || t.contains('damag')) return Photos.damagedShirt;
  if (t.contains('deliver') || t.contains('✅') || t.contains('🧺') || t.contains('ready')) return Photos.towels;
  if (t.contains('pickup') || t.contains('🛵') || t.contains('way')) return Photos.van;
  if (t.contains('clean') || t.contains('🫧') || t.contains('wash')) return Photos.washer;
  if (t.contains('wallet') || t.contains('🪫') || t.contains('earn')) return Photos.wallet;
  return null;
}

/// The title without its emoji: the picture beside it already says it.
String plainTitle(String title) =>
    title.replaceAll(RegExp(r'[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{200D}]', unicode: true), '').trim();

String _ago(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  if (d.inHours < 24) return '${d.inHours} h';
  if (d.inDays < 7) return DateFormat('EEE').format(at);
  return DateFormat('d MMM').format(at);
}

/// The notification centre: order updates, offers and alerts, newest first.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.laundry = false});

  /// Laundries and admins see alerts in place of offers.
  final bool laundry;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _filter = 'all';
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await notes.load();
      if (mounted) setState(() => _error = null);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _open(AppNote n) {
    Navigator.pop(context);
    notes.open(n);
  }

  @override
  Widget build(BuildContext context) {
    final filters = widget.laundry ? const {'all': 'All', 'order': 'Orders', 'alert': 'Alerts'} : const {'all': 'All', 'order': 'Orders', 'offer': 'Offers'};
    final markRead = ListenableBuilder(
      listenable: notes,
      builder: (context, _) => notes.unread == 0
          ? const SizedBox.shrink()
          : TextButton.icon(
              style: widget.laundry
                  ? TextButton.styleFrom(foregroundColor: navy, backgroundColor: const Color(0xFFE9CD8E), visualDensity: VisualDensity.compact)
                  : TextButton.styleFrom(foregroundColor: ink),
              onPressed: () => notes.markRead(),
              icon: const Icon(Icons.done_rounded, size: 18),
              label: const Text('Mark all read'),
            ),
    );
    final settings = IconButton(
      tooltip: 'Notification settings',
      icon: const Icon(Icons.tune_rounded),
      onPressed: () => showNotificationSettings(context, laundry: widget.laundry),
    );
    return Scaffold(
      backgroundColor: pageGrey,
      appBar: widget.laundry
          ? PartnerAppBar(
              title: 'Notifications',
              actions: [
                Padding(padding: const EdgeInsets.only(right: 4), child: markRead),
                settings,
              ],
            )
          : AppBar(backgroundColor: pageGrey, title: const Text('Notifications'), actions: [markRead, settings]),
      body: ListenableBuilder(
        listenable: notes,
        builder: (context, _) {
          if (!notes.loaded) return _error != null ? ErrorNote(message: _error!, onRetry: _load) : const PageLoader();
          final shown = [
            for (final n in notes.items)
              if (_filter == 'all' || n.kind == _filter) n,
          ];
          final today = DateTime.now();
          bool isToday(AppNote n) => n.at.year == today.year && n.at.month == today.month && n.at.day == today.day;
          final groups = {
            'Today': [
              for (final n in shown)
                if (isToday(n)) n,
            ],
            'Earlier': [
              for (final n in shown)
                if (!isToday(n)) n,
            ],
          };
          return RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                TabSwitch(
                  labels: filters.values.toList(),
                  selected: filters.keys.toList().indexOf(_filter),
                  onSelected: (i) => setState(() => _filter = filters.keys.elementAt(i)),
                ),
                const SizedBox(height: 4),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: EmptyNote(icon: Icons.notifications_none_rounded, title: "You're all caught up", detail: 'Order updates and offers show up here.'),
                  ),
                for (final g in groups.entries)
                  if (g.value.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 14, 0, 8),
                      child: Text(
                        g.key.toUpperCase(),
                        style: const TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1),
                      ),
                    ),
                    for (final n in g.value) NoteTile(note: n, onTap: () => _open(n)),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class NoteTile extends StatelessWidget {
  const NoteTile({super.key, required this.note, required this.onTap});
  final AppNote note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = note;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: softCard(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: creamTile(radius: 14),
                      alignment: Alignment.center,
                      child: switch (notePhoto(n)) {
                        final photo? => Photo(photo, size: 46),
                        null => ArtImage(noteArt(n), size: 32),
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  plainTitle(n.title),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: ink, height: 1.25),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(_ago(n.at), style: const TextStyle(color: muted, fontSize: 12)),
                              if (!n.read) ...[
                                const SizedBox(width: 6),
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: const BoxDecoration(color: Color(0xFFE5484D), shape: BoxShape.circle),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(n.body, style: const TextStyle(color: Color(0xFF3B4656), fontSize: 13.5, height: 1.35)),
                          if (const {
                                'track': 'Track order',
                                'deals': 'See deals',
                                'coins': 'See your coins',
                                'problems': 'See the report',
                                'order': 'See order',
                              }[n.action]
                              case final link?) ...[
                            const SizedBox(height: 8),
                            Text(
                              '$link  ›',
                              style: const TextStyle(color: deepGold, fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (n.image != null) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                      aspectRatio: 2,
                      child: Image.network(
                        '$apiBaseUrl/api/mobile/${n.image}',
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(color: ivory),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The bell with the unread count, for headers.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, required this.onTap, this.light = false, this.plain = false});
  final VoidCallback onTap;

  /// On a dark header.
  final bool light;

  /// Just the outline bell with a red dot when there is something unread, as in the home header.
  final bool plain;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: notes,
    builder: (context, _) => Semantics(
      button: true,
      label: notes.unread == 0 ? 'Notifications' : 'Notifications, ${notes.unread} unread',
      excludeSemantics: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 46,
          height: 46,
          child: plain
              ? Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(Icons.notifications_none_rounded, color: light ? Colors.white : midnight, size: 28),
                    if (notes.unread > 0)
                      Positioned(
                        right: 11,
                        top: 10,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE5484D),
                            shape: BoxShape.circle,
                            border: Border.all(color: light ? midnight : Colors.white, width: 1.5),
                          ),
                        ),
                      ),
                  ],
                )
              : Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: light ? Colors.black.withValues(alpha: .25) : const Color(0xFFF2F4F8), shape: BoxShape.circle),
                      child: Icon(Icons.notifications_rounded, color: light ? ivory : midnight, size: 25),
                    ),
                    if (notes.unread > 0)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 20),
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFC0255B),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: light ? midnight : Colors.white, width: 2),
                          ),
                          child: Text(
                            notes.unread > 9 ? '9+' : '${notes.unread}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    ),
  );
}

/// Switches for what is pushed to the phone. The notification centre keeps every order update either way.
Future<void> showNotificationSettings(BuildContext context, {bool laundry = false}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (context) => ListenableBuilder(
    listenable: notes,
    builder: (context, _) {
      Future<void> change(Future<void> Function() save) async {
        try {
          await save();
        } on ApiException catch (e) {
          if (context.mounted) showMessage(context, e.message);
        }
      }

      final p = notes.prefs;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  'Notify me about',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink),
                ),
              ),
              SwitchListTile(
                title: const Text('Order updates', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Pickup, cleaning, delivery and live tracking'),
                value: p.orderUpdates,
                onChanged: (v) => change(() => notes.savePrefs(orderUpdates: v)),
              ),
              if (laundry)
                SwitchListTile(
                  title: const Text('New orders and alerts', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('New orders, cancellations, ratings and wallet'),
                  value: p.alerts,
                  onChanged: (v) => change(() => notes.savePrefs(alerts: v)),
                )
              else
                SwitchListTile(
                  title: const Text('Offers and deals', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('At most one a day'),
                  value: p.offers,
                  onChanged: (v) => change(() => notes.savePrefs(offers: v)),
                ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text('Order updates always stay in this list, even with the switch off.', style: TextStyle(color: muted, fontSize: 12.5)),
              ),
            ],
          ),
        ),
      );
    },
  ),
);
