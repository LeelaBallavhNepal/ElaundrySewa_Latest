import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart' show Json, Order;
import '../state.dart';
import '../ui.dart';
import 'shop_picks.dart';

/// One of our friends' games, from the admin's game links under Offers.
class FriendGame {
  FriendGame.fromJson(Json j)
      : id = j['id'],
        title = j['title'],
        text = j['text'],
        link = j['link'],
        store = j['store'],
        picture = j['picture'],
        moments = List<String>.from(j['moments'] ?? const ['waiting', 'washing', 'delivery']);
  final String id, title;
  final String? text, link, store, picture;

  /// When it fits: "waiting" for pickup, "washing" while clothes are cleaned, "delivery" while they come back.
  final List<String> moments;
}

/// What the customer is waiting for in this order, so the game fits the moment. Null when no game fits:
/// orders that aren't placed yet, are done, or are cancelled.
String? momentFor(Order o) {
  if (o.atCounter) return o.status == 'PickedUp' || o.status == 'Washing' ? 'washing' : null;
  return switch (o.status) {
    'Confirmed' || 'ForPickup' => 'waiting',
    'PickedUp' || 'Washing' => 'washing',
    'Ready' || 'InDelivery' => 'delivery',
    _ => null,
  };
}

/// One game for a moment. The same order shows the same game for a day, then the next one, so it rotates calmly.
FriendGame? gameFor(List<FriendGame> games, String moment, {String seed = ''}) {
  final fits = [for (final g in games) if (g.moments.contains(moment) && g.link != null) g];
  if (fits.isEmpty) return null;
  final day = DateTime.now().difference(DateTime(2026)).inDays;
  return fits[(seed.codeUnits.fold(0, (a, c) => a + c) + day) % fits.length];
}

Future<void> openGame(BuildContext context, FriendGame g) => openPick(context, g.link!, offerId: g.id);

/// The game's own App Store icon, rounded like on the phone's home screen.
class GameIcon extends StatelessWidget {
  const GameIcon(this.game, {super.key, this.size = 56});
  final FriendGame game;
  final double size;

  @override
  Widget build(BuildContext context) {
    final blank = Container(color: const Color(0xFFE9ECF5), alignment: Alignment.center, child: Icon(Icons.sports_esports_rounded, color: muted, size: size * .5));
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .23),
      child: SizedBox.square(
        dimension: size,
        child: game.picture == null
            ? blank
            : Image.network('$apiBaseUrl/api/mobile/${game.picture}', fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => blank),
      ),
    );
  }
}

/// A small "Partner" tag, so nobody mistakes a game for part of their order.
class PartnerTag extends StatelessWidget {
  const PartnerTag({super.key, this.dark = false});
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: dark ? const Color(0x26FFFFFF) : pageGrey,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: dark ? const Color(0x33FFFFFF) : hairline),
        ),
        child: Text('Partner', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: dark ? const Color(0xCCFFFFFF) : muted, letterSpacing: .3)),
      );
}

/// A row like the App Store's: icon, name, line, and a Get button that opens the store.
class GameRow extends StatelessWidget {
  const GameRow(this.game, {super.key});
  final FriendGame game;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => openGame(context, game),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              GameIcon(game, size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(game.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: ink, height: 1.25)),
                    if (game.text != null) Text(game.text!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 12.5)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _GetButton(onTap: () => openGame(context, game)),
            ],
          ),
        ),
      );
}

class _GetButton extends StatelessWidget {
  const _GetButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Get on the App Store',
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFFEEF1F8), borderRadius: BorderRadius.circular(20)),
            child: const Text('Get', style: TextStyle(color: Color(0xFF1F5BD8), fontWeight: FontWeight.w800)),
          ),
        ),
      );
}

/// On an order's page while the customer waits: one game that fits the moment, which they can close for this order.
class OrderGameCard extends StatefulWidget {
  const OrderGameCard({super.key, required this.order});
  final Order order;

  @override
  State<OrderGameCard> createState() => _OrderGameCardState();
}

class _OrderGameCardState extends State<OrderGameCard> {
  bool _hidden = true;

  String get _key => 'hideGames:${widget.order.id}';

  @override
  void initState() {
    super.initState();
    if (picks.value == null) picks.load();
    readSaved(_key).then((v) {
      if (mounted) setState(() => _hidden = v == '1');
    });
  }

  void _close() {
    setState(() => _hidden = true);
    save(_key, '1');
  }

  static const _headings = {
    'waiting': 'Play while you wait for pickup',
    'washing': 'Play while your clothes get fresh',
    'delivery': 'Play while your clothes are on the way',
  };

  @override
  Widget build(BuildContext context) {
    final moment = momentFor(widget.order);
    if (_hidden || moment == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: picks,
      builder: (context, feed, _) {
        final game = feed == null ? null : gameFor(feed.games, moment, seed: widget.order.id);
        if (game == null) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.fromLTRB(4, 12, 4, 12),
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
          decoration: softCard(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(_headings[moment]!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: ink))),
                  const PartnerTag(),
                  IconButton(
                    tooltip: 'Hide games on this order',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 18, color: muted),
                    onPressed: _close,
                  ),
                ],
              ),
              Padding(padding: const EdgeInsets.only(right: 8), child: GameRow(game)),
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text('A game by our friends. Opens the App Store.', style: TextStyle(color: muted, fontSize: 11.5)),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// On the coins page: all the friends' games, as a short list, clearly apart from the ways to earn coins.
class FriendsGamesList extends StatelessWidget {
  const FriendsGamesList({super.key});

  @override
  Widget build(BuildContext context) {
    if (picks.value == null) picks.load();
    return ValueListenableBuilder(
      valueListenable: picks,
      builder: (context, feed, _) {
        final games = [for (final g in feed?.games ?? const <FriendGame>[]) if (g.link != null) g];
        if (games.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Games by our friends', trailing: PartnerTag()),
            const Text('Made by friends of eLaundry Sewa. Each opens its App Store page.', style: TextStyle(color: muted, fontSize: 12.5)),
            const SizedBox(height: 4),
            for (final (i, g) in games.indexed) ...[if (i > 0) const Divider(height: 1, color: hairline, indent: 68), GameRow(g)],
          ],
        );
      },
    );
  }
}

/// On the home page: one game a day, in a dark banner. "Not now" hides game banners there for three days.
class HomeGameBanner extends StatefulWidget {
  const HomeGameBanner({super.key, required this.games});
  final List<FriendGame> games;

  @override
  State<HomeGameBanner> createState() => _HomeGameBannerState();
}

class _HomeGameBannerState extends State<HomeGameBanner> {
  static const _key = 'gamesHiddenUntil';
  bool _hidden = true;

  @override
  void initState() {
    super.initState();
    readSaved(_key).then((v) {
      final until = DateTime.tryParse(v ?? '');
      if (mounted) setState(() => _hidden = until != null && until.isAfter(DateTime.now()));
    });
  }

  void _notNow() {
    setState(() => _hidden = true);
    save(_key, DateTime.now().add(const Duration(days: 3)).toIso8601String());
  }

  @override
  Widget build(BuildContext context) {
    final playable = [for (final g in widget.games) if (g.link != null) g];
    if (_hidden || playable.isEmpty) return const SizedBox.shrink();
    final game = playable[DateTime.now().difference(DateTime(2026)).inDays % playable.length];
    return Pressable(
      onTap: () => openGame(context, game),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(colors: [Color(0xFF2A1F4F), Color(0xFF120D26)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('GAME OF THE DAY · BY OUR FRIENDS', style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .8)),
                ),
                const PartnerTag(dark: true),
                IconButton(
                  tooltip: 'Not now',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xB3FFFFFF)),
                  onPressed: _notNow,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  GameIcon(game, size: 60),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(game.title, style: const TextStyle(color: Color(0xFFFFE7A8), fontWeight: FontWeight.w800, fontSize: 15.5)),
                        if (game.text != null) Text(game.text!, style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 12.5)),
                        if (game.store != null) Text(game.store!, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 11)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: const LinearGradient(colors: [Color(0xFFFBE3A6), champagne]),
                      border: Border.all(color: const Color(0xFF8A6A2C)),
                    ),
                    child: const Text('Play', style: TextStyle(color: Color(0xFF5B3D0B), fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
