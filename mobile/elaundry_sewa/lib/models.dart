import 'dart:math';

import 'package:intl/intl.dart';

typedef Json = Map<String, dynamic>;

String rupees(num amount) => '${amount < 0 ? '-' : ''}₹${NumberFormat('#,##,##0.##', 'en_IN').format(amount.abs())}';

class Account {
  Account.fromJson(Json j)
    : firstName = j['firstName'],
      lastName = j['lastName'],
      email = j['email'] ?? '', // customers registered by phone have none
      phone = j['phone'] ?? '',
      role = j['role'],
      approved = j['approved'],
      premium = j['premium'] ?? false;
  final String firstName, lastName, email, phone, role;
  final bool approved, premium;
  String get name => '$firstName $lastName'.trim();
}

class CatalogItem {
  const CatalogItem({required this.id, required this.name, required this.category, required this.price, required this.service, this.active = true});
  CatalogItem.fromJson(Json j)
    : id = j['id'],
      name = j['name'],
      category = j['category'],
      price = (j['price'] as num).toDouble(),
      service = j['service'],
      active = j['active'] ?? true;
  final String id, name, category, service;
  final double price;

  /// Sent to the laundry itself only: customers never see items that are switched off.
  final bool active;
}

/// A laundry as customers see it.
class Shop {
  Shop.fromJson(Json j)
    : id = j['id'],
      name = j['name'],
      about = j['about'],
      area = j['area'],
      phone = j['phone'],
      logo = j['logo'],
      services = List<String>.from(j['services'] ?? const []),
      km = (j['km'] as num?)?.toDouble(),
      rating = (j['rating'] as num?)?.toDouble(),
      ratings = j['ratings'] ?? 0;
  final String id, name;
  final String? about, area, phone, logo;
  final List<String> services;

  /// Known only when the customer shared a location and the laundry saved its own.
  final double? km, rating;
  final int ratings;
}

/// Something the admin shows on the home page: a banner, product, app or ad.
class Offer {
  Offer.fromJson(Json j)
    : id = j['id'],
      kind = j['kind'],
      title = j['title'],
      text = j['text'],
      link = j['link'],
      style = j['style'],
      goesWith = j['goesWith'],
      picture = j['picture'],
      store = j['store'],
      startsOn = _day(j['startsOn']),
      endsOn = _day(j['endsOn']),
      active = j['active'],
      opened = j['opened'];
  final String id, kind, title;
  final String? text, link, style, goesWith, picture, store;
  final DateTime? startsOn, endsOn;
  final bool active;
  final int opened;

  static DateTime? _day(String? s) => s == null ? null : DateTime.parse(s);
}

/// A friendly suggestion on the home page.
class Note {
  Note.fromJson(Json j) : id = j['id'], title = j['title'], text = j['text'], action = j['action'], target = j['target'];
  final String id, title, text, action;
  final String? target;
}

class HomeFeed {
  HomeFeed.fromJson(Json j)
    : banners = _offers(j['banners']),
      products = _offers(j['products']),
      apps = _offers(j['apps']),
      near = [for (final s in j['near']) Shop.fromJson(s)],
      top = [for (final s in j['top']) Shop.fromJson(s)],
      notes = [for (final n in j['notes']) Note.fromJson(n)],
      rewardsOn = j['rewards']['on'],
      balance = j['rewards']['balance'],
      canSpin = j['rewards']['canSpin'],
      coinsPerAd = j['rewards']['coinsPerAd'],
      adsLeft = j['rewards']['adsLeft'],
      referrerCoins = j['rewards']['referrerCoins'] ?? 0,
      friendCoins = j['rewards']['friendCoins'] ?? 0,
      donated = j['giving']?['donated'] ?? 0,
      coinsPerDonatedPiece = j['giving']?['coinsPerPiece'] ?? 0,
      askedFeatures = {...?(j['giving']?['asked'] as List?)?.cast<String>()},
      remindOn = j['remindOn'] == null ? null : DateTime.parse(j['remindOn']);
  final List<Offer> banners, products, apps;
  final List<Shop> near, top;
  final List<Note> notes;
  final bool rewardsOn, canSpin;
  final int balance, coinsPerAd, adsLeft;

  /// Coins for inviting a friend, and for the friend, once the friend's first order is delivered.
  final int referrerCoins, friendCoins;

  /// Old clothes they have given away with pickups, and the coins each piece earns (0 while rewards are off).
  final int donated, coinsPerDonatedPiece;

  /// Coming-soon features they asked to hear about.
  final Set<String> askedFeatures;
  final DateTime? remindOn;

  static List<Offer> _offers(List<dynamic> list) => [for (final o in list) Offer.fromJson(o)];
}

class Wallet {
  Wallet.fromJson(Json j)
    : on = j['on'],
      balance = j['balance'],
      coinsPerRupee = j['coinsPerRupee'],
      maxDiscountPercent = j['maxDiscountPercent'],
      coinsPer100Rupees = j['coinsPer100Rupees'],
      coinsPerAd = j['coinsPerAd'],
      prizes = List<int>.from(j['prizes']),
      wheel = j['wheel'] == null ? [for (final p in j['prizes']) WheelSlice('coins', p)] : [for (final s in j['wheel']) WheelSlice(s['kind'], s['coins'])],
      canSpin = j['canSpin'],
      adsLeft = j['adsLeft'],
      coinsPerDonatedPiece = j['coinsPerDonatedPiece'] ?? 0,
      donated = j['donated'] ?? 0,
      referrerCoins = j['referrerCoins'] ?? 0,
      entries = [for (final e in j['entries']) CoinEntry.fromJson(e)];
  final bool on, canSpin;
  final int balance, coinsPerRupee, maxDiscountPercent, coinsPer100Rupees, coinsPerAd, adsLeft;

  /// Coins for each old piece given away with a pickup, and how many they have given.
  final int coinsPerDonatedPiece, donated;

  /// Coins for each friend whose first order is delivered.
  final int referrerCoins;
  final List<int> prizes;

  /// The spin wheel's slices in order: coins, deals and misses.
  final List<WheelSlice> wheel;
  final List<CoinEntry> entries;

  /// Whole rupees off, worked out the same way as on the server.
  int discount(double clothes) => on ? min(balance ~/ coinsPerRupee, (clothes * maxDiscountPercent / 100).floor()) : 0;
}

/// One slice of the spin wheel: [kind] is coins, deal (a shopping deal to open) or none (better luck next time).
class WheelSlice {
  const WheelSlice(this.kind, this.coins);
  final String kind;
  final int coins;

  String get label => switch (kind) {
    'coins' => '$coins',
    'deal' => 'DEAL',
    _ => 'OOPS',
  };
}

class CoinEntry {
  CoinEntry.fromJson(Json j) : coins = j['coins'], kind = j['kind'], order = j['order'], at = DateTime.parse(j['at']);
  final int coins;
  final String kind;
  final String? order;
  final DateTime at;

  String get label => switch (kind) {
    'Spin' => 'Won on the wheel',
    'Ad' => 'Watched an ad',
    'OrderReward' => 'Reward for $order',
    'Spent' => 'Used on $order',
    'Converted' => 'Moved to your fee wallet',
    'Donation' => 'For clothes you donated with $order',
    'Referral' => 'A friend you invited got their first order',
    'Joined' => "Welcome bonus for joining with a friend's code",
    _ => 'Returned from $order',
  };
}

/// The signed-in laundry's own shop.
class MyShop {
  MyShop.fromJson(Json j)
    : id = j['id'],
      name = j['name'],
      about = j['about'],
      area = j['area'],
      phone = j['phone'],
      logo = j['logo'],
      open = j['open'],
      located = j['located'] ?? false,
      items = [for (final i in j['items']) CatalogItem.fromJson(i)];
  final String id, name;
  final String? about, area, phone, logo;
  final bool open, located;
  final List<CatalogItem> items;

  List<String> get services => {for (final i in items) i.service}.toList();
  Json details({required bool open}) => {'name': name, 'about': about, 'area': area, 'phone': phone, 'open': open};
}

class Catalog {
  Catalog.fromJson(Json j)
    : shop = Shop.fromJson(j['shop']),
      items = [for (final i in j['items']) CatalogItem.fromJson(i)],
      preferences = List<String>.from(j['preferences']),
      platformFee = (j['platformFee'] as num).toDouble(),
      deliveryFee = (j['deliveryFee'] as num).toDouble(),
      turnaround = Duration(hours: j['turnaroundHours']);
  final Shop shop;
  final List<CatalogItem> items;
  final List<String> preferences;
  final double platformFee, deliveryFee;
  final Duration turnaround;
  late final byId = {for (final i in items) i.id: i};
  late final services = {for (final i in items) i.service}.toList();
}

class ScannedItem {
  ScannedItem.fromJson(Json j) : priceId = j['priceId'], count = j['count'], unsure = j['confidence'] != 'high', seen = j['seen'] ?? '';
  final String priceId, seen;
  final int count;
  final bool unsure;
}

class ScanResult {
  ScanResult.fromJson(Json j) : items = [for (final i in j['items']) ScannedItem.fromJson(i)], unmatched = List<String>.from(j['unmatched']), demo = j['demo'];
  final List<ScannedItem> items;
  final List<String> unmatched;
  final bool demo;
}

class Address {
  Address.fromJson(Json j)
    : id = j['id'],
      label = j['label'] ?? 'Address',
      street = j['street'],
      landmark = j['landmark'],
      city = j['city'],
      state = j['state'],
      pincode = j['pincode'],
      phone = j['contactPhone'] ?? '';
  final String id, label, street, city, state, pincode, phone;
  final String? landmark;
  String get full => [street, if (landmark?.isNotEmpty ?? false) 'Near $landmark', '$city, $state $pincode'].join('\n');
}

/// Times are the laundry's local time and are shown as they are.
class Slot {
  const Slot(this.from, this.to);
  Slot.fromJson(Json j) : from = DateTime.parse(j['from']), to = DateTime.parse(j['to']);
  final DateTime from, to;
  DateTime get day => DateTime(from.year, from.month, from.day);
  String get time => '${DateFormat('h a').format(from)} – ${DateFormat('h a').format(to)}';
  String get label => '${DateFormat('EEE d MMM').format(from)}, $time';

  static List<Slot> deliverable(List<Slot> all, Slot pickup, Duration turnaround) => [
    for (final s in all)
      if (!s.from.isBefore(pickup.to.add(turnaround))) s,
  ];
}

/// The pickup and delivery times on offer, and whether "book now" is open.
class Times {
  Times.fromJson(Json j)
    : pickups = [for (final s in j['pickup']) Slot.fromJson(s)],
      deliveries = [for (final s in j['delivery']) Slot.fromJson(s)],
      now = j['now'] == null ? null : Slot.fromJson(j['now']),
      nowFrom = j['nowHours']?['from'] ?? 7,
      nowUntil = j['nowHours']?['until'] ?? 19,
      nowMinutes = j['nowHours']?['minutes'] ?? 60;
  final List<Slot> pickups, deliveries;

  /// Null outside the hours "book now" is offered.
  final Slot? now;
  final int nowFrom, nowUntil, nowMinutes;

  String get nowHours => '${_hour(nowFrom)} to ${_hour(nowUntil)}';
  static String _hour(int h) => DateFormat('h a').format(DateTime(2026, 1, 1, h));
}

class OrderItem {
  OrderItem.fromJson(Json j) : name = j['name'], count = j['count'], price = (j['price'] as num).toDouble(), note = j['note'], photo = j['photo'];
  final String name;
  final int count;
  final double price;
  final String? note;

  /// The id of the customer's photo of it, kept with the order; several items may share one.
  final String? photo;

  /// Where to load the photo, with the sign-in (only the customer, the laundry and admins may see it).
  String? photoPath(String orderId) => photo == null ? null : 'orders/$orderId/photos/$photo';
}

class GarmentTag {
  GarmentTag.fromJson(Json j) : code = j['code'], number = j['number'], item = j['item'], scanned = j['scanned'];
  final String code, item;
  final int number;

  /// Scanned in the order's current step.
  final bool scanned;
}

class Order {
  Order.fromJson(Json j)
    : id = j['id'],
      number = j['number'],
      status = j['status'],
      amount = (j['amount'] as num).toDouble(),
      payment = j['paymentMethod'],
      pieces = j['pieces'],
      items = [for (final i in j['items']) OrderItem.fromJson(i)],
      pickup = _slot(j, 'pickup'),
      pickupNow = j['pickupNow'] ?? false,
      delivery = _slot(j, 'delivery'),
      preferences = List<String>.from(j['preferences']),
      instructions = j['instructions'],
      area = j['area'] ?? '',
      address = j['address'] == null ? null : Address.fromJson(j['address']),
      customer = j['customer'],
      phone = j['phone'],
      pin = j['deliveryPin'],
      earnings = (j['earnings'] as num?)?.toDouble(),
      platformFee = (j['platformFee'] as num?)?.toDouble(),
      deliveryFee = (j['deliveryFee'] as num?)?.toDouble(),
      clothes = (j['clothes'] as num?)?.toDouble(),
      margin = (j['margin'] as num?)?.toDouble(),
      vendorFee = (j['vendorFee'] as num?)?.toDouble(),
      canCancel = j['canCancel'] ?? false,
      canPay = j['canPay'] ?? false,
      canDecline = j['canDecline'] ?? false,
      atCounter = j['atCounter'] ?? false,
      shop = j['shop'],
      shopId = j['shopId'],
      discount = (j['discount'] as num? ?? 0).toDouble(),
      canRate = j['canRate'] ?? false,
      stars = j['stars'],
      comment = j['comment'],
      care = j['care'],
      speed = j['speed'],
      service = j['service'],
      coinsEarned = j['coinsEarned'] ?? 0,
      donatePieces = j['donatePieces'] ?? 0,
      donatedPieces = j['donatedPieces'],
      donationCoins = j['donationCoins'] ?? 0,
      tags = [for (final t in j['tags'] ?? const []) GarmentTag.fromJson(t)],
      servicerName = j['servicer']?['name'],
      servicerPhone = j['servicer']?['phone'],
      history = {for (final h in j['history'] ?? const []) h['status'] as String: DateTime.parse(h['at'])};

  final String id, number, status, payment, area;
  final double amount;

  /// Fees are on the customer's and the laundry's bill; clothes, margin and earnings go to the laundry only.
  final double? earnings, platformFee, deliveryFee, clothes, margin, vendorFee;
  final int pieces;
  final List<OrderItem> items;
  final Slot? pickup, delivery;

  /// Booked for pickup as soon as possible, within [pickup].
  final bool pickupNow;
  final List<String> preferences;
  final String? instructions, customer, phone, pin, servicerName, servicerPhone;
  final Address? address;

  /// Handed in and collected at the laundry.
  final bool atCounter;
  final bool canCancel, canDecline, canRate;

  /// Paid online and not paid yet: the customer can pay with Razorpay's checkout.
  final bool canPay;
  final String? shop, shopId, comment;

  /// Rupees paid with coins. Already taken off [amount].
  final double discount;
  final int coinsEarned;

  /// Old clothes to give away with this pickup, as the customer said, and as the laundry counted (null until pickup).
  final int donatePieces;
  final int? donatedPieces;
  final int donationCoins;
  final int? stars;

  /// The three parts of the customer's rating: garment care, speed and service, 1 to 5.
  final int? care, speed, service;
  final List<GarmentTag> tags;
  final Map<String, DateTime> history;

  static Slot? _slot(Json j, String name) => j['${name}From'] == null ? null : Slot(DateTime.parse(j['${name}From']), DateTime.parse(j['${name}To']));

  bool get active => status != 'Completed' && status != 'Cancelled';

  /// Website orders and app orders paid online came to eLaundrySewa; the rest are paid to the laundry in cash.
  bool get paidOnline => payment == 'Paid online' || payment == 'Website order';

  /// On the way to collect the clothes, or to bring them back: the servicer needs the address, a call and directions.
  bool get onTrip => !atCounter && (status == 'ForPickup' || status == 'InDelivery');

  /// Past the promised time: not picked up by the end of the pickup slot, or not back by the end of the delivery slot.
  bool get overdue {
    final now = DateTime.now();
    if (!active) return false;
    if ((status == 'Confirmed' || status == 'ForPickup') && pickup != null) return now.isAfter(pickup!.to);
    return delivery != null && status != 'Completed' && now.isAfter(delivery!.to);
  }

  /// When the clothes are collected, as customers and laundries see it.
  String? get pickupText => pickup == null
      ? null
      : pickupNow
      ? 'Now, by ${DateFormat('h:mm a').format(pickup!.to)}'
      : pickup!.label;

  /// The normal path, in order, with the wording customers and servicers see.
  Map<String, String> get steps => atCounter ? _counterSteps : _deliverySteps;
  static const _counterSteps = {'PickedUp': 'Received at the laundry', 'Washing': 'Being cleaned', 'Ready': 'Ready to collect', 'Completed': 'Collected'};
  static const _deliverySteps = {
    'Confirmed': 'Order placed',
    'ForPickup': 'Servicer on the way for pickup',
    'PickedUp': 'Picked up',
    'Washing': 'Being cleaned',
    'Ready': 'Ready for delivery',
    'InDelivery': 'Out for delivery',
    'Completed': 'Delivered',
  };

  String get statusLabel =>
      steps[status] ??
      const {
        'Cancelled': 'Cancelled',
        'PendingAddress': 'Address needed (finish on website)',
        'ConfirmOrder': 'Payment pending',
        'PaymentFailed': 'Payment failed',
      }[status] ??
      'In progress';

  /// What the servicer's button says in each status.
  String? get nextAction => atCounter && status == 'Ready' ? 'Hand over to customer' : _nextAction[status];
  static const _nextAction = {
    'ForPickup': 'Confirm pickup',
    'PickedUp': 'Start cleaning',
    'Washing': 'Mark as ready',
    'Ready': 'Start delivery',
    'InDelivery': 'Complete delivery',
  };
}
