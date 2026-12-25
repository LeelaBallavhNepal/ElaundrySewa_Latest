import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api.dart';
import 'app_config.dart';
import 'job_alerts.dart';
import 'live_share.dart';
import 'models.dart';
import 'notifications.dart';
import 'push.dart';
import 'reminders.dart';

const _storage = FlutterSecureStorage();

/// Small choices kept on this phone.
Future<String?> readSaved(String key) => _storage.read(key: key);
Future<void> save(String key, String? value) => _storage.write(key: key, value: value);

final api = Api();

/// How long the app waits for the server at start-up before it says it can't reach it.
const startupTimeout = Duration(seconds: 8);

final session = Session();
final cart = Cart();

class Session extends ChangeNotifier {
  Account? account;
  bool loading = true;
  String? startupError;

  Future<void> restore() async {
    loading = true;
    startupError = null;
    notifyListeners();
    api.onSignedOut = _clear;
    // Support contact and ad units: not waited for, the built-in ones are used until they arrive.
    appConfig.load();
    try {
      api.token = await _storage.read(key: 'token');
      if (api.token != null) {
        // A shorter wait than other requests: with no way to the server the splash would otherwise stay for twenty seconds.
        account = Account.fromJson(await api.get('me', timeout: startupTimeout));
        await cart.restore();
      }
    } on ApiException catch (e) {
      // No status: the request never got an answer, whether refused or timed out.
      if (e.status != 401) startupError = e.status == null ? "Can't reach eLaundrySewa. Check your internet connection." : e.message;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    final data = await api.post('auth/login', {'email': email, 'password': password});
    api.token = data['token'];
    await _storage.write(key: 'token', value: api.token);
    account = Account.fromJson(data['user']);
    notifyListeners();
  }

  Future<void> refresh() async {
    account = Account.fromJson(await api.get('me'));
    notifyListeners();
  }

  Future<void> signOut() async {
    await push.stop();
    try {
      await api.post('auth/logout');
    } on ApiException {
      // Signing out on this phone must work offline too.
    }
    _clear();
  }

  void _clear() {
    api.token = null;
    account = null;
    _storage.delete(key: 'token');
    reminders.cancel();
    jobAlerts.stop();
    notes.stop();
    liveShare.stop();
    push.stop(tellServer: false);
    cart.reset();
    notifyListeners();
  }
}

class CartLine {
  CartLine(this.item, this.count, [this.note = '', this.photo]);
  final CatalogItem item;
  int count;
  String note;

  /// A picture of the clothes on this phone: the scan they were found in, or one taken for this line.
  String? photo;
  double get total => item.price * count;
}

/// Items from one laundry's price list.
class Cart extends ChangeNotifier {
  Cart({this.counter = false});

  /// Taken in at the laundry's counter: no delivery fee, and not saved on the phone.
  final bool counter;
  Catalog? catalog;
  final lines = <String, CartLine>{};

  int get pieces => lines.values.fold(0, (n, l) => n + l.count);
  double get subtotal => lines.values.fold(0, (n, l) => n + l.total);
  double get deliveryFee => counter ? 0 : catalog?.deliveryFee ?? 0;
  double get total => lines.isEmpty ? 0 : subtotal + (catalog?.platformFee ?? 0) + deliveryFee;

  /// [photoIds] are the server's ids for the lines' photos, by the photo's path on this phone.
  List<Json> linesJson([Map<String, String> photoIds = const {}]) => [
    for (final l in lines.values) {'priceId': l.item.id, 'count': l.count, if (l.note.isNotEmpty) 'note': l.note, 'photoId': ?photoIds[l.photo]},
  ];

  /// Lines still needing a photo. Every piece sent for pickup is photographed, as evidence of what was handed over;
  /// at the counter the laundry has the clothes in front of it.
  List<CartLine> get needPhotos => counter
      ? const []
      : [
          for (final l in lines.values)
            if (l.photo == null) l,
        ];

  Map<String, List<CartLine>> get byCategory {
    final groups = <String, List<CartLine>>{};
    for (final l in lines.values) {
      groups.putIfAbsent(l.item.category, () => []).add(l);
    }
    return groups;
  }

  Future<void> restore() async {
    final saved = await _storage.read(key: 'cart');
    final data = saved == null ? null : jsonDecode(saved);
    if (data is! Map) return;
    try {
      final prices = catalog = await api.catalog(data['shop']);
      lines.clear();
      for (final l in data['lines']) {
        final item = prices.byId[l['id']];
        if (item != null) lines[item.id] = CartLine(item, l['count'], l['note'], l['photo']);
      }
    } on ApiException catch (e) {
      if (e.status != 404) rethrow; // the laundry has closed: the customer chooses again
    }
    notifyListeners();
  }

  /// Switches to a laundry's price list and empties the cart.
  Future<void> choose(String shopId) async {
    catalog = await api.catalog(shopId);
    lines.clear();
    _changed();
  }

  void reset() {
    catalog = null;
    lines.clear();
    _changed();
  }

  /// Fetches current prices and fees, so the total shown is the one charged.
  Future<void> refreshPrices() async {
    final prices = catalog = await api.catalog(catalog!.shop.id);
    for (final line in lines.values.toList()) {
      final item = prices.byId[line.item.id];
      if (item == null) {
        lines.remove(line.item.id);
      } else {
        lines[item.id] = CartLine(item, line.count, line.note, line.photo);
      }
    }
    _changed();
  }

  /// A [photo] is kept for the line; a line that has one keeps it when more of the item is added without.
  void add(CatalogItem item, int count, {String? photo}) {
    final line = lines.putIfAbsent(item.id, () => CartLine(item, 0));
    line.count = (line.count + count).clamp(1, 99);
    if (photo != null) line.photo = photo;
    _changed();
  }

  void setPhoto(CatalogItem item, String? photo) {
    lines[item.id]?.photo = photo;
    _changed();
  }

  void setCount(CatalogItem item, int count) {
    if (count <= 0) {
      lines.remove(item.id);
    } else {
      lines[item.id]?.count = count.clamp(1, 99);
    }
    _changed();
  }

  void setNote(CatalogItem item, String note) {
    lines[item.id]?.note = note;
    _changed();
  }

  void clear() {
    lines.clear();
    _changed();
  }

  void _changed() {
    notifyListeners();
    if (counter) return;
    _storage.write(
      key: 'cart',
      value: catalog == null
          ? null
          : jsonEncode({
              'shop': catalog!.shop.id,
              'lines': [
                for (final l in lines.values) {'id': l.item.id, 'count': l.count, 'note': l.note, 'photo': ?l.photo},
              ],
            }),
    );
  }
}
