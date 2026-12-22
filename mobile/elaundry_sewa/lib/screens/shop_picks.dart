import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ads.dart';
import '../api.dart';
import '../art.dart';
import '../models.dart' show Json, rupees;
import '../state.dart';
import '../ui.dart';
import 'deals.dart' show dealGreen;


/// Something to buy on Flipkart: a search for an idea, or one product when the server has the API token.
class PickItem {
  PickItem.fromJson(Json j)
      : title = j['title'],
        text = j['text'],
        art = j['art'] ?? '',
        link = j['link'],
        image = j['image'],
        price = (j['price'] as num?)?.toDouble(),
        mrp = (j['mrp'] as num?)?.toDouble(),
        offerId = j['offerId'];
  final String title, art, link;
  final String? text, image, offerId;
  final double? price, mrp;

  /// Pictures from Flipkart are full links; the admin's own come from our server.
  String? get imageUrl => image == null ? null : (image!.startsWith('https://') ? image : '$apiBaseUrl/api/mobile/$image');

  int? get percentOff => price != null && mrp != null && mrp! > price! ? ((mrp! - price!) * 100 / mrp!).round() : null;
}

class OutfitCombo {
  OutfitCombo.fromJson(Json j)
      : id = j['id'],
        title = j['title'],
        text = j['text'],
        items = [for (final i in j['items']) PickItem.fromJson(i)];
  final String id, title, text;
  final List<PickItem> items;
}

class GamePromo {
  GamePromo.fromJson(Json j)
      : title = j['title'],
        text = j['text'],
        ios = j['ios'],
        android = j['android'],
        store = j['store'];
  final String title;
  final String? text, ios, android, store;

  String? get link => !kIsWeb && Platform.isAndroid ? android : ios;
}

/// What the home page shows besides laundry. Order data never leaves the server: it only sends back these picks.
class PicksFeed {
  PicksFeed.fromJson(Json j)
      : label = j['label'],
        sample = j['sample'] ?? false,
        live = j['live'] ?? false,
        lookTitle = j['look']?['title'],
        lookReason = j['look']?['reason'],
        look = [for (final i in j['look']?['items'] ?? const []) PickItem.fromJson(i)],
        combos = [for (final c in j['combos']) OutfitCombo.fromJson(c)],
        deals = [for (final d in j['deals']) PickItem.fromJson(d)],
        game = j['game'] == null ? null : GamePromo.fromJson(j['game']),
        appAds = j['ads']?['app'] ?? false;
  final String label;
  final bool sample, live, appAds;
  final String? lookTitle, lookReason;
  final List<PickItem> look, deals;
  final List<OutfitCombo> combos;
  final GamePromo? game;

  bool get isEmpty => look.isEmpty && combos.isEmpty && deals.isEmpty && game == null;
}

/// The last picks, kept while the app is open so the home page shows them at once.
final picks = PicksLoader();

class PicksLoader extends ValueNotifier<PicksFeed?> {
  PicksLoader() : super(null);

  Future<void> load() async {
    try {
      value = PicksFeed.fromJson(await api.get('picks'));
    } on Exception {
      // Picks are extra: on a failure the page keeps the last ones, or none.
    }
  }
}

/// A picture for a pick: Flipkart's or the admin's photo, else one of the app's own.
Art _art(String hint) => switch (hint.toLowerCase()) {
      'jewellery' => Art.gem,
      'bag' => Art.package,
      'belt' => Art.label,
      'cap' => Art.tshirt,
      'sponge' => Art.sponge,
      'umbrella' || 'sunglasses' => Art.star,
      'sandal' => Art.heel,
      'pants' => Art.jeans,
      'jacket' || 'sweater' => Art.coat,
      'basket' => Art.basket,
      'towel' => Art.soap,
      'sneaker' => Art.shoe,
      _ => Art.forItem(hint),
    };

Future<void> openPick(BuildContext context, String link, {String? offerId}) async {
  final uri = Uri.tryParse(link);
  if (uri == null) return;
  if (offerId != null) api.post('offers/$offerId/opened').ignore();
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } on Exception {
    // The same message as when nothing can open it.
  }
  if (context.mounted) showMessage(context, "Couldn't open the link.");
}

/// "Complete the look", outfit combos, deals and the friends' game, edge to edge with the page's 16 margins inside.
class ShopPicks extends StatefulWidget {
  const ShopPicks({super.key});

  @override
  State<ShopPicks> createState() => _ShopPicksState();
}

class _ShopPicksState extends State<ShopPicks> {
  @override
  void initState() {
    super.initState();
    if (picks.value == null) picks.load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: picks,
        builder: (context, feed, _) {
          if (feed == null || feed.isEmpty) return const SizedBox.shrink();
          const gap = SizedBox(height: 16);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (feed.look.isNotEmpty) ...[
                _margin(SectionTitle(feed.lookTitle ?? 'Complete the look', trailing: _SponsoredTag(feed.label))),
                if (feed.lookReason != null)
                  _margin(
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(feed.lookReason!, style: const TextStyle(color: dealGreen, fontWeight: FontWeight.w600, fontSize: 13)),
                    ),
                  ),
                _row([for (final p in feed.look) _ProductCard(p)]),
                gap,
              ],
              if (feed.combos.isNotEmpty) ...[
                _margin(SectionTitle('Outfit combos', trailing: _SponsoredTag(feed.label))),
                _row([for (final c in feed.combos) _ComboCard(c, label: feed.label)]),
                gap,
              ],
              if (feed.deals.isNotEmpty) ...[
                _margin(SectionTitle('New deals', trailing: _SponsoredTag(feed.label))),
                _row([for (final d in feed.deals) _DealTile(d)], gap: 10),
                gap,
              ],
              if (feed.look.isNotEmpty || feed.combos.isNotEmpty || feed.deals.isNotEmpty)
                _margin(
                  Text(
                    feed.live
                        ? 'Sponsored. These links go to Flipkart, and we may earn a commission when you buy. Prices are Flipkart\'s and may change.'
                        : 'Sponsored. These links go to Flipkart, and we may earn a commission when you buy.',
                    style: const TextStyle(color: muted, fontSize: 11.5),
                  ),
                ),
              if (feed.game case final game? when game.link != null) ...[gap, _margin(_GameBanner(game))],
            ],
          );
        },
      );

  static Widget _margin(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child);

  static Widget _row(List<Widget> cards, {double gap = 12}) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final (i, c) in cards.indexed) Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : gap), child: c)],
          ),
        ),
      );
}

/// The one ad banner on the home page, when the admin has app ads on and the app is built with an ad unit.
class HomeAd extends StatelessWidget {
  const HomeAd({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: picks,
        builder: (context, feed, _) => feed?.appAds ?? false ? const Padding(padding: EdgeInsets.only(top: 16), child: AdBanner()) : const SizedBox.shrink(),
      );
}

class _SponsoredTag extends StatelessWidget {
  const _SponsoredTag(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: pageGrey, borderRadius: BorderRadius.circular(20), border: Border.all(color: hairline)),
        child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: muted)),
      );
}

class _PickPicture extends StatelessWidget {
  const _PickPicture(this.item, {required this.size});
  final PickItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final art = Container(color: const Color(0xFFF4F6FA), alignment: Alignment.center, child: ArtImage(_art(item.art), size: size * .46));
    final url = item.imageUrl;
    return url == null
        ? art
        : Container(
            color: Colors.white,
            padding: const EdgeInsets.all(8),
            child: Image.network(url, fit: BoxFit.contain, excludeFromSemantics: true, errorBuilder: (_, _, _) => art),
          );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard(this.p);
  final PickItem p;

  @override
  Widget build(BuildContext context) {
    final off = p.percentOff;
    return Pressable(
      onTap: () => openPick(context, p.link, offerId: p.offerId),
      child: SizedBox(
        width: 140,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(aspectRatio: 1, child: _PickPicture(p, size: 140)),
            ),
            const SizedBox(height: 10),
            Text(
              p.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, color: ink, fontSize: 13.5, height: 1.3),
            ),
            const SizedBox(height: 2),
            if (p.price != null)
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: rupees(p.price!), style: const TextStyle(fontWeight: FontWeight.w800, color: ink)),
                  if (off != null) ...[
                    const TextSpan(text: '  '),
                    TextSpan(text: rupees(p.mrp!), style: const TextStyle(color: muted, decoration: TextDecoration.lineThrough)),
                    TextSpan(text: '  $off% off', style: const TextStyle(color: dealGreen, fontWeight: FontWeight.w700)),
                  ],
                ]),
                style: const TextStyle(fontSize: 12.5),
              )
            else if (p.text != null)
              Text(p.text!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: dealGreen, fontSize: 12, fontWeight: FontWeight.w600)),
            const Spacer(),
            const Text('On Flipkart', style: TextStyle(color: muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _ComboCard extends StatelessWidget {
  const _ComboCard(this.combo, {required this.label});
  final OutfitCombo combo;
  final String label;

  void _open(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(combo.title, trailing: _SponsoredTag(label)),
                for (final i in combo.items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox.square(dimension: 48, child: _PickPicture(i, size: 48))),
                    title: Text(i.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('See prices on Flipkart'),
                    trailing: const Icon(Icons.open_in_new_rounded, size: 18, color: muted),
                    onTap: () => openPick(sheet, i.link),
                  ),
                const SizedBox(height: 8),
                const Text('We may earn a commission when you buy through these links.', style: TextStyle(color: muted, fontSize: 11.5)),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => _open(context),
        child: Container(
          width: 230,
          decoration: softCard(),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 104,
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [ivory, Color(0xFFF1E6CF)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final (i, item) in combo.items.take(3).indexed)
                      Transform.translate(
                        offset: Offset(i == 1 ? 0 : (i == 0 ? 8 : -8), i == 1 ? -6 : 6),
                        child: ArtImage(_art(item.art), size: i == 1 ? 66 : 54),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(combo.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: ink)),
                    const SizedBox(height: 2),
                    Text(combo.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 12.5)),
                    const SizedBox(height: 10),
                    const Row(
                      children: [
                        Text('Shop the look', style: TextStyle(color: deepGold, fontWeight: FontWeight.w800, fontSize: 13)),
                        SizedBox(width: 4),
                        Icon(Icons.arrow_forward_rounded, size: 16, color: deepGold),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _DealTile extends StatelessWidget {
  const _DealTile(this.d);
  final PickItem d;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => openPick(context, d.link, offerId: d.offerId),
        child: Container(
          width: 236,
          padding: const EdgeInsets.all(10),
          decoration: softCard(radius: 16),
          child: Row(
            children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox.square(dimension: 60, child: _PickPicture(d, size: 60))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: midnight, borderRadius: BorderRadius.circular(6)),
                      child: const Text('DEAL', style: TextStyle(color: Color(0xFFFFE7A8), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
                    ),
                    const SizedBox(height: 4),
                    Text(d.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: ink, height: 1.25)),
                    if (d.text != null) Text(d.text!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

/// The friends' game, as a dark banner with a gold Play button.
class _GameBanner extends StatelessWidget {
  const _GameBanner(this.game);
  final GamePromo game;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => openPick(context, game.link!),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(colors: [Color(0xFF2A1F4F), Color(0xFF120D26)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x33FFE7A8), border: Border.all(color: const Color(0x66FFE7A8))),
                alignment: Alignment.center,
                child: const ArtImage(Art.gem, size: 38),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('GAME FROM OUR FRIENDS', style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .9)),
                    const SizedBox(height: 2),
                    Text(game.title, style: const TextStyle(color: Color(0xFFFFE7A8), fontWeight: FontWeight.w800, fontSize: 15.5)),
                    if (game.text != null) ...[
                      const SizedBox(height: 2),
                      Text(game.text!, style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 12.5)),
                    ],
                    if (game.store != null) ...[
                      const SizedBox(height: 4),
                      Text(game.store!, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 11)),
                    ],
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
      );
}
