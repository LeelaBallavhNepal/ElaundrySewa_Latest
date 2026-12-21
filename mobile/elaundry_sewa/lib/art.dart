import 'package:material_ui/material_ui.dart';

/// Colourful 3D pictures for clothes, services and rewards, from Microsoft's Fluent Emoji
/// (MIT licence, in assets/art/LICENSE.txt).
enum Art {
  tshirt('t_shirt'),
  shirt('necktie'),
  dress('dress'),
  coat('coat'),
  jeans('jeans'),
  socks('socks'),
  shoe('running_shoe'),
  basket('basket'),
  soap('soap'),
  bubbles('bubbles'),
  bed('bed'),
  sari('sari'),
  sponge('sponge'),
  sparkles('sparkles'),
  coin('coin'),
  crown('crown'),
  gift('wrapped_gift'),
  die('game_die'),
  tv('television'),
  pin('round_pushpin'),
  gem('gem_stone'),
  truck('delivery_truck'),
  stopwatch('stopwatch'),
  chart('bar_chart'),
  window('window'),
  scarf('scarf'),
  kimono('kimono'),
  top('womans_clothes'),
  label('label'),
  moneyBag('money_bag'),
  party('party_popper'),
  star('glowing_star'),
  trophy('trophy'),
  thread('thread'),
  calendar('calendar'),
  package('package'),
  lotion('lotion_bottle'),
  boot('womans_boot'),
  heel('high_heeled_shoe'),
  gloves('gloves'),
  shorts('shorts'),
  check('check_mark_button'),
  tree('christmas_tree'),
  people('busts_in_silhouette'),
  store('convenience_store'),
  receipt('receipt'),
  megaphone('megaphone'),
  growth('chart_increasing'),
  hourglass('hourglass_done'),
  bell('bell');

  const Art(this.file);
  final String file;
  String get path => 'assets/art/$file.png';

  /// A picture for a piece of clothing, by the words in its name.
  static Art forItem(String name) {
    final s = name.toLowerCase();
    bool has(List<String> words) => words.any(s.contains);
    if (has(['saree', 'sari'])) return sari;
    if (has(['lehenga', 'kimono', 'sherwani'])) return kimono;
    if (has(['jean', 'pant', 'trouser', 'denim'])) return jeans;
    if (has(['short'])) return shorts;
    if (has(['suit', 'coat', 'jacket', 'blazer', 'sweater', 'woollen', 'hoodie'])) return coat;
    if (has(['shirt'])) return s.contains('t-shirt') || s.contains('tshirt') || s.contains('t shirt') ? tshirt : shirt;
    if (has(['dress', 'gown', 'frock'])) return dress;
    if (has(['kurta', 'top', 'blouse', 'kurti'])) return top;
    if (has(['sock'])) return socks;
    if (has(['boot'])) return boot;
    if (has(['heel', 'sandal'])) return heel;
    if (has(['shoe', 'sneaker', 'footwear'])) return shoe;
    if (has(['blanket', 'bed', 'sheet', 'quilt', 'pillow', 'duvet', 'comforter'])) return bed;
    if (has(['curtain'])) return window;
    if (has(['scarf', 'shawl', 'stole', 'dupatta', 'muffler'])) return scarf;
    if (has(['glove'])) return gloves;
    if (has(['towel'])) return soap;
    return tshirt;
  }

  /// Two pictures for a service: the main one first.
  static (Art, Art) forService(String service) {
    final s = service.toLowerCase();
    if (s.contains('iron') || s.contains('press')) return (shirt, sparkles);
    if (s.contains('dry')) return (coat, sari);
    if (s.contains('shoe') || s.contains('sneaker')) return (shoe, sponge);
    if (s.contains('curtain') || s.contains('carpet')) return (window, bubbles);
    if (s.contains('bed') || s.contains('blanket') || s.contains('quilt')) return (bed, scarf);
    if (s.contains('stain') || s.contains('premium') || s.contains('care')) return (gem, sparkles);
    if (s.contains('wash') || s.contains('laundry')) return (basket, tshirt);
    return (tshirt, bubbles);
  }
}

class ArtImage extends StatelessWidget {
  const ArtImage(this.art, {super.key, required this.size});
  final Art art;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(art.path, width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, excludeFromSemantics: true);
}
