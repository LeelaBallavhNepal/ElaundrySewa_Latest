import 'dart:async';

import 'package:flutter/widgets.dart';

import 'api.dart';
import 'models.dart';
import 'state.dart';

/// An order a laundry could accept, as the alerts see it.
class NewJob {
  NewJob.fromJson(Json j)
      : id = j['id'],
        number = j['number'],
        area = (j['area'] as String? ?? '').trim(),
        pickupNow = j['pickupNow'] ?? false;
  final String id, number, area;
  final bool pickupNow;

  String get summary => pickupNow ? '$number · pickup now' : [number, if (area.isNotEmpty) area].join(' · ');
}

final jobAlerts = JobAlerts();

/// Notices new orders while the laundry's app is open, by asking the server every few seconds.
/// Push notifications cover the time when the app is closed.
class JobAlerts extends ChangeNotifier with WidgetsBindingObserver {
  JobAlerts({Future<dynamic> Function()? fetch, this.every = const Duration(seconds: 20)}) : _fetch = fetch ?? (() => api.get('jobs/new'));

  final Future<dynamic> Function() _fetch;
  final Duration every;
  Timer? _timer;
  bool _running = false, _primed = false, _checking = false;
  final _seen = <String>{};

  /// Orders this laundry could accept now.
  int count = 0;

  /// Arrived since the laundry last opened New jobs, newest first.
  List<NewJob> fresh = [];

  final _arrived = StreamController<List<NewJob>>.broadcast();
  final _openNew = StreamController<void>.broadcast();

  /// New orders, each time some arrive.
  Stream<List<NewJob>> get arrived => _arrived.stream;

  /// A tapped notification asks for the New jobs list.
  Stream<void> get openNewRequests => _openNew.stream;
  void openNew() => _openNew.add(null);

  void start() {
    if (_running) return;
    _running = true;
    WidgetsBinding.instance.addObserver(this);
    check();
    _tick();
  }

  void stop() {
    if (!_running) return;
    _running = false;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _seen.clear();
    _primed = false;
    fresh = [];
    count = 0;
    notifyListeners();
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) => check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_running) return;
    if (state == AppLifecycleState.resumed) {
      check();
      _tick();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  /// The first answer only learns what is already there; later ones announce what is new.
  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    try {
      final data = await _fetch() as Map;
      final latest = [for (final j in data['latest']) NewJob.fromJson(j)];
      final news = [for (final j in latest) if (!_seen.contains(j.id)) j];
      _seen.addAll(latest.map((j) => j.id));
      count = data['count'];
      if (_primed && news.isNotEmpty) {
        fresh = [...news, ...fresh.where((f) => !news.any((n) => n.id == f.id))];
        _arrived.add(news);
      }
      _primed = true;
      notifyListeners();
    } on ApiException {
      // Offline or not approved yet: try again on the next tick.
    } finally {
      _checking = false;
    }
  }

  void markSeen() {
    if (fresh.isEmpty) return;
    fresh = [];
    notifyListeners();
  }
}
