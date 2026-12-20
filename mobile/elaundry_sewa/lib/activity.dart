import 'dart:convert';

import 'models.dart';
import 'state.dart';

/// What this customer does in the app, kept on this phone only, to suggest things they may want.
class Activity {
  Activity({Map<String, int>? clothes, Map<String, int>? searches, Map<String, int>? services, Map<String, int>? shops, Map<String, String>? shopNames})
    : clothes = clothes ?? {},
      searches = searches ?? {},
      services = services ?? {},
      shops = shops ?? {},
      shopNames = shopNames ?? {};

  /// Clothes put in the cart, by scan or by hand, with how many pieces.
  final Map<String, int> clothes;
  final Map<String, int> searches, services;

  /// Laundries opened, by id, and their names.
  final Map<String, int> shops;
  final Map<String, String> shopNames;

  static const _key = 'activity';
  static const _keep = 40;

  static Future<Activity> load() async {
    try {
      final saved = await readSaved(_key);
      if (saved == null) return Activity();
      final j = jsonDecode(saved) as Map<String, dynamic>;
      Map<String, int> counts(String k) => {for (final e in (j[k] as Map? ?? {}).entries) e.key as String: e.value as int};
      return Activity(
        clothes: counts('clothes'),
        searches: counts('searches'),
        services: counts('services'),
        shops: counts('shops'),
        shopNames: {for (final e in (j['shopNames'] as Map? ?? {}).entries) e.key as String: e.value as String},
      );
    } on Object {
      return Activity(); // an unreadable log only loses suggestions
    }
  }

  Future<void> _save() => save(
    _key,
    jsonEncode({'clothes': _trim(clothes), 'searches': _trim(searches), 'services': _trim(services), 'shops': _trim(shops), 'shopNames': shopNames}),
  );

  /// The most used entries only, so the log stays small.
  static Map<String, int> _trim(Map<String, int> m) {
    if (m.length <= _keep) return m;
    final top = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(top.take(_keep));
  }

  static String _clean(String s) => s.trim().toLowerCase();

  void addClothes(String name, int pieces, String service) {
    if (pieces <= 0 || name.trim().isEmpty) return;
    clothes.update(_clean(name), (n) => n + pieces, ifAbsent: () => pieces);
    services.update(service, (n) => n + 1, ifAbsent: () => 1);
    _save();
  }

  void searched(String words) {
    final w = _clean(words);
    if (w.length < 2) return;
    searches.update(w, (n) => n + 1, ifAbsent: () => 1);
    _save();
  }

  void openedShop(Shop shop) {
    shops.update(shop.id, (n) => n + 1, ifAbsent: () => 1);
    shopNames[shop.id] = shop.name;
    _save();
  }

  bool get isEmpty => clothes.isEmpty && searches.isEmpty && services.isEmpty && shops.isEmpty;

  /// Every word of interest, weighted by how often it came up.
  Map<String, int> get words {
    final all = <String, int>{};
    void add(Map<String, int> from, int weight) {
      for (final e in from.entries) {
        for (final w in e.key.split(RegExp(r'[^a-z0-9]+'))) {
          if (w.length > 2) all.update(w, (n) => n + e.value * weight, ifAbsent: () => e.value * weight);
        }
      }
    }

    add(clothes, 2);
    add(searches, 1);
    return all;
  }

  /// The laundry opened most often, as its id.
  String? get favouriteShop => shops.isEmpty ? null : (shops.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
}

/// Puts the items newly added to the cart into the activity log.
class CartWatcher {
  CartWatcher(this.activity) {
    _last = _snapshot();
    cart.addListener(_changed);
  }
  final Activity activity;
  late Map<String, int> _last;

  Map<String, int> _snapshot() => {for (final l in cart.lines.values) l.item.id: l.count};

  void _changed() {
    final now = _snapshot();
    for (final l in cart.lines.values) {
      final more = l.count - (_last[l.item.id] ?? 0);
      if (more > 0) activity.addClothes(l.item.name, more, l.item.service);
    }
    _last = now;
  }

  void dispose() => cart.removeListener(_changed);
}

/// An affiliate product picked for this customer, with why.
class Suggestion {
  const Suggestion(this.offer, this.reason);
  final Offer offer;
  final String? reason;
}

/// Ranks the products the server sent (already ordered by what this customer has washed)
/// by what they scanned, added and searched for on this phone.
List<Suggestion> suggest(List<Offer> products, Activity activity) {
  final words = activity.words;
  final scored = <(Suggestion, int, int)>[];
  for (final (i, p) in products.indexed) {
    final tags = [
      for (final t in (p.goesWith ?? '').toLowerCase().split(','))
        if (t.trim().isNotEmpty) t.trim(),
    ];
    var score = 0;
    String? because;
    var best = 0;
    for (final t in tags) {
      for (final w in t.split(RegExp(r'[^a-z0-9]+')).where((w) => w.length > 2)) {
        final n = words[w] ?? words['${w}s'] ?? (w.endsWith('s') ? words[w.substring(0, w.length - 1)] : null) ?? 0;
        score += n;
        if (n > best) {
          best = n;
          because = t;
        }
      }
    }
    scored.add((Suggestion(p, because == null ? null : 'For your ${because[0].toUpperCase()}${because.substring(1)}'), score, i));
  }
  // Higher score first; the server's order breaks ties.
  scored.sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : a.$3.compareTo(b.$3));
  return [for (final s in scored) s.$1];
}

/// The services to show first: the ones this customer uses most, then the rest as listed.
List<T> byUse<T>(List<T> services, String Function(T) name, Activity activity) {
  final list = [...services];
  final order = {for (final (i, s) in services.indexed) name(s): i};
  list.sort((a, b) {
    final d = (activity.services[name(b)] ?? 0).compareTo(activity.services[name(a)] ?? 0);
    return d != 0 ? d : order[name(a)]!.compareTo(order[name(b)]!);
  });
  return list;
}
