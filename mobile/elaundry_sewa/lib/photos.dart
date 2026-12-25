import 'package:material_ui/material_ui.dart';

/// The photo-style pictures in assets/ui, with transparent backgrounds.
abstract final class Photos {
  static const _ui = 'assets/ui';

  static const basket = '$_ui/heroes/full-laundry-basket.png';
  static const towels = '$_ui/heroes/folded-towels-orchid.png';
  static const scanPhone = '$_ui/heroes/scan-clothes-phone.png';
  static const giftCoins = '$_ui/heroes/gift-with-coins.png';
  static const donationBox = '$_ui/heroes/donation-box.png';
  static const storefront = '$_ui/heroes/laundry-storefront.png';
  static const storeInside = '$_ui/heroes/laundry-store-interior.png';

  static const coin = '$_ui/rewards-and-operations/single-coin.png';
  static const coins = '$_ui/rewards-and-operations/coin-stack.png';
  static const wheel = '$_ui/rewards-and-operations/prize-wheel.png';
  static const giftBox = '$_ui/rewards-and-operations/gift-box.png';
  static const iron = '$_ui/rewards-and-operations/clothes-iron.png';
  static const shoeCleaning = '$_ui/rewards-and-operations/shoe-cleaning.png';
  static const washer = '$_ui/rewards-and-operations/washing-machine.png';
  static const van = '$_ui/rewards-and-operations/delivery-van.png';
  static const wallet = '$_ui/rewards-and-operations/wallet.png';
  static const gamepad = '$_ui/rewards-and-operations/game-controller.png';
  static const star = '$_ui/rewards-and-operations/gold-star.png';
  static const play = '$_ui/extras/play-button.png';
  static const friends = '$_ui/extras/referral-group.png';
  static const bag = '$_ui/extras/laundry-delivery-bag.png';
  static const discountTag = '$_ui/extras/discount-tag.png';
  static const medal = '$_ui/extras/reward-medallion.png';
  static const scanner = '$_ui/extras/handheld-scanner.png';
  static const labelPrinter = '$_ui/extras/thermal-label-printer.png';
  static const damagedShirt = '$_ui/extras/damaged-shirt.png';
  static const register = '$_ui/extras/cash-register.png';
  static const parcel = '$_ui/rewards-and-operations/parcel.png';
  static const pin = '$_ui/rewards-and-operations/map-location-pin.png';
  static const qrTag = '$_ui/rewards-and-operations/garment-qr-tag.png';
  static const hanger = '$_ui/rewards-and-operations/garment-hanger.png';
  static const detergent = '$_ui/rewards-and-operations/detergent-bottle.png';
  static const emptyBasket = '$_ui/heroes/empty-laundry-basket.png';
  static const reportGraphic = '$_ui/heroes/premium-report-graphic.png';

  static String garment(String name) => '$_ui/garments/$name.png';

  /// The clothes most people send, in the order the home page shows them.
  static final everyday = [
    for (final g in [
      'white-shirt',
      'navy-tshirt',
      'traditional-saree',
      'blue-jeans',
      'mustard-kurta',
      'navy-blazer',
      'pink-blouse',
      'black-formal-trousers',
      'white-bedsheets',
      'blue-curtains',
    ])
      garment(g),
  ];

  /// Words in an item's name, and the garment photo for them; the first match wins, so longer names come first.
  static final _items = <(List<String>, String)>[
    (['t-shirt', 'tshirt', 't shirt', 'tee'], 'navy-tshirt'),
    (['three piece', '3 piece'], 'navy-three-piece-suit'),
    (['salwar', 'kameez', 'churidar', 'ladies suit'], 'salwar-kameez'),
    (['sherwani'], 'blue-sherwani'),
    (['leather'], 'brown-leather-jacket'),
    (['overcoat', 'long coat', 'trench'], 'camel-overcoat'),
    (['winter coat'], 'long-winter-coat'),
    (['jacket', 'hoodie', 'puffer'], 'black-winter-jacket'),
    (['blazer', 'coat', 'suit'], 'navy-blazer'),
    (['saree', 'sari', 'lehenga'], 'traditional-saree'),
    (['jeans', 'denim'], 'blue-jeans'),
    (['chino'], 'beige-chinos'),
    (['kurta', 'kurti'], 'mustard-kurta'),
    (['short', 'half pant', 'bermuda'], 'beige-shorts'),
    (['pajama', 'pyjama', 'night'], 'pajama-trousers'),
    (['trouser', 'pant', 'formal', 'legging'], 'black-formal-trousers'),
    (['cardigan', 'knit'], 'cream-knit-sweater'),
    (['sweater', 'jumper', 'pullover', 'sweatshirt'], 'grey-sweater'),
    (['dress', 'gown', 'frock'], 'blue-dress'),
    (['blouse', 'top'], 'pink-blouse'),
    (['shawl', 'dupatta', 'stole'], 'burgundy-shawl'),
    (['scarf', 'muffler'], 'burgundy-scarf'),
    (['tie'], 'green-tie'),
    (['cap', 'hat'], 'navy-cap'),
    (['curtain', 'drape'], 'blue-curtains'),
    (['bedsheet', 'bed sheet', 'sheet', 'blanket', 'quilt', 'duvet', 'comforter', 'bed'], 'white-bedsheets'),
    (['towel'], 'folded-towels'),
    (['cushion', 'pillow'], 'beige-cushion'),
    (['boot'], 'winter-boots'),
    (['shoe', 'sneaker', 'sandal', 'footwear'], 'white-sneakers'),
    (['striped'], 'striped-shirt'),
    (['shirt'], 'white-shirt'),
  ];

  /// The garment photo for an item, by the words in its name; null when none fits.
  static String? forItem(String name) {
    final n = name.toLowerCase();
    for (final (words, file) in _items) {
      if (words.any(n.contains)) return garment(file);
    }
    return null;
  }

  /// The photo for a kind of service.
  static String forService(String service) {
    final s = service.toLowerCase();
    if (s.contains('iron') || s.contains('press')) return iron;
    if (s.contains('shoe') || s.contains('sneaker')) return shoeCleaning;
    if (s.contains('dry')) return garment('navy-blazer');
    if (s.contains('curtain') || s.contains('carpet')) return garment('blue-curtains');
    if (s.contains('bed') || s.contains('blanket')) return garment('white-bedsheets');
    if (s.contains('wash') || s.contains('clean') || s.contains('laundry')) return garment('white-shirt');
    return garment('folded-towels');
  }
}

/// A picture from assets/ui, fitted into a square without cropping.
class Photo extends StatelessWidget {
  const Photo(this.path, {super.key, required this.size});
  final String path;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Image.asset(path, width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, excludeFromSemantics: true);
}

/// An item's garment photo, or a hanger when no photo fits its name.
class ItemPhoto extends StatelessWidget {
  const ItemPhoto(this.name, {super.key, required this.size});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Photo(Photos.forItem(name) ?? Photos.hanger, size: size);
}

/// A picture for where an order is: a basket when placed, a van on the road, a washer while cleaning.
String orderStatusPhoto(String status, {bool atCounter = false}) => switch (status) {
  'Confirmed' => Photos.basket,
  'ForPickup' => Photos.bag,
  'PickedUp' || 'Washing' => Photos.washer,
  'Ready' => atCounter ? Photos.hanger : Photos.parcel,
  'InDelivery' => Photos.van,
  'Completed' => Photos.towels,
  'ConfirmOrder' || 'PaymentFailed' => Photos.wallet,
  'PendingAddress' => Photos.pin,
  'Cancelled' => Photos.emptyBasket,
  _ => Photos.basket,
};
