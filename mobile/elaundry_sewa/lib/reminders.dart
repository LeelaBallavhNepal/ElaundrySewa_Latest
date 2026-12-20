import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'state.dart';

final reminders = Reminders();

/// Friendly reminders the phone shows by itself. Off until the customer turns them on.
class Reminders extends ChangeNotifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  HomeFeed? _feed;
  bool on = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('reminders', 'Laundry reminders', channelDescription: 'When your clothes may be due for a wash'),
    iOS: DarwinNotificationDetails(),
  );

  Future<void> _start() => _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
      );

  /// False when the phone doesn't allow notifications.
  Future<bool> turn({required bool on}) async {
    if (on) {
      await _start();
      final allowed = await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission() ??
          await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, sound: true) ??
          false;
      if (!allowed) return false;
    }
    this.on = on;
    notifyListeners();
    await save('reminders', on ? 'on' : null);
    on ? await _plan() : await cancel();
    return true;
  }

  /// Called with every fresh home page, so reminders follow the latest order.
  Future<void> update(HomeFeed feed) async {
    _feed = feed;
    on = await readSaved('reminders') != null;
    notifyListeners();
    if (on) await _plan();
  }

  Future<void> _plan() async {
    await cancel();
    final wash = _feed?.remindOn;
    if (wash == null) return;
    await _at(1, wash, 'Oh! Are your clothes dirty again?', "It's been a week since your last wash. Shall we pick them up?");
    final buy = _feed!.notes.where((n) => n.action == 'offer').firstOrNull;
    if (buy != null) await _at(2, wash.add(const Duration(days: 3)), buy.title, buy.text);
  }

  Future<void> _at(int id, DateTime when, String title, String body) async {
    if (when.isBefore(DateTime.now())) return;
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      // The same moment in UTC, so the phone's time zone isn't needed.
      scheduledDate: tz.TZDateTime.from(when, tz.UTC),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<void> cancel() async {
    try {
      await _start();
      for (final id in [1, 2]) {
        await _plugin.cancel(id: id);
      }
    } on PlatformException {
      // Nothing was planned on this phone.
    } on MissingPluginException {
      // Not a phone.
    }
  }
}
