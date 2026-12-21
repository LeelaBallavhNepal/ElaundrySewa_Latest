import 'dart:async';

import 'package:flutter/widgets.dart';

import 'api.dart';
import 'models.dart';
import 'state.dart';

/// One entry in the notification centre: the same words as the push that went with it.
class AppNote {
  AppNote.fromJson(Json j)
      : id = j['id'],
        kind = j['kind'],
        title = j['title'],
        body = j['body'],
        image = j['image'],
        orderId = j['orderId'],
        action = j['action'],
        at = DateTime.parse(j['at'] as String).toLocal(),
        read = j['read'] ?? false;
  final String id, kind, title, body;
  final String? image, orderId, action;
  final DateTime at;
  bool read;

  bool get isOrder => kind == 'order';
  bool get isOffer => kind == 'offer';
}

/// What a person wants pushed to their phone. The notification centre keeps order updates either way.
class NotePrefs {
  const NotePrefs({this.orderUpdates = true, this.offers = true, this.alerts = true});
  NotePrefs.fromJson(Json j)
      : orderUpdates = j['orderUpdates'] ?? true,
        offers = j['offers'] ?? true,
        alerts = j['alerts'] ?? true;
  final bool orderUpdates, offers, alerts;
}

final notes = NotificationCenter();

/// Keeps the bell's badge right while the app is open, and holds the latest list.
class NotificationCenter extends ChangeNotifier with WidgetsBindingObserver {
  NotificationCenter({this.every = const Duration(seconds: 45)});
  final Duration every;
  Timer? _timer;
  bool _running = false;

  int unread = 0;
  List<AppNote> items = [];
  NotePrefs prefs = const NotePrefs();

  /// False until the server has Firebase set up: the centre still works.
  bool pushOn = false;
  bool loaded = false;

  final _opens = StreamController<AppNote>.broadcast();

  /// A notification was tapped, in the list or on the phone's lock screen.
  Stream<AppNote> get opens => _opens.stream;

  void start() {
    if (_running) return;
    _running = true;
    WidgetsBinding.instance.addObserver(this);
    checkUnread();
    _timer = Timer.periodic(every, (_) => checkUnread());
  }

  void stop() {
    if (!_running) return;
    _running = false;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unread = 0;
    items = [];
    loaded = false;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) checkUnread();
  }

  Future<void> checkUnread() async {
    try {
      final n = (await api.get('notifications/unread'))['count'] as int;
      if (n != unread) {
        unread = n;
        notifyListeners();
      }
    } on ApiException {
      // Offline: try again later.
    }
  }

  Future<void> load() async {
    final data = await api.get('notifications') as Map;
    items = [for (final n in data['items']) AppNote.fromJson(n)];
    unread = data['unread'];
    pushOn = data['push'] ?? false;
    prefs = NotePrefs.fromJson(data['prefs']);
    loaded = true;
    notifyListeners();
  }

  /// A push arrived while the app was open.
  void received() {
    checkUnread();
    if (loaded) load().ignore();
  }

  Future<void> markRead([AppNote? one]) async {
    if (one != null && one.read) return;
    for (final n in items) {
      if (one == null || n.id == one.id) n.read = true;
    }
    unread = one == null ? 0 : (unread - 1).clamp(0, 1 << 20);
    notifyListeners();
    try {
      final r = await api.post('notifications/read', {'ids': [?one?.id]});
      unread = r['count'];
      notifyListeners();
    } on ApiException {
      // The mark is saved next time.
    }
  }

  Future<void> savePrefs({bool? orderUpdates, bool? offers, bool? alerts}) async {
    prefs = NotePrefs.fromJson(await api.post('notifications/prefs', {'orderUpdates': ?orderUpdates, 'offers': ?offers, 'alerts': ?alerts}));
    notifyListeners();
  }

  void open(AppNote note) {
    markRead(note);
    _opens.add(note);
  }

  /// From a push's data, when the phone's notification is tapped.
  void openFromPush(Map<String, dynamic> data) => _opens.add(AppNote.fromJson({
        'id': '',
        'kind': data['type'] == 'new_order' ? 'alert' : data['type'] ?? 'alert',
        'title': '',
        'body': '',
        'orderId': data['orderId'],
        'action': data['type'] == 'new_order' ? 'jobs' : data['action'],
        'at': DateTime.now().toUtc().toIso8601String(),
        'read': true,
      }));
}
