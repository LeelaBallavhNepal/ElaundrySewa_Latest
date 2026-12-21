import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'api.dart';
import 'job_alerts.dart';
import 'notifications.dart';
import 'state.dart';

// Firebase settings, given at build time with --dart-define (see the app's README).
// Without them the app runs as before, and laundries see new orders only while the app is open.
const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
const _androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
const _iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');

/// The Android channels the server's pushes use. Each shows as its own switch in the phone's notification settings.
const newOrdersChannel = AndroidNotificationChannel(
  'new_orders',
  'New orders',
  description: 'A customer placed an order your laundry can take',
  importance: Importance.high,
);
const orderUpdatesChannel = AndroidNotificationChannel(
  'order_updates',
  'Order updates',
  description: 'Pickup, cleaning and delivery of your orders',
  importance: Importance.high,
);
const offersChannel = AndroidNotificationChannel('offers', 'Offers', description: 'Deals on laundry services');
const alertsChannel = AndroidNotificationChannel(
  'alerts',
  'Shop and admin alerts',
  description: 'Cancellations, ratings, wallet and sign-ups',
  importance: Importance.high,
);

final push = Push();

/// Push notifications for everyone, through Firebase Cloud Messaging: order updates and offers for customers,
/// new orders and alerts for laundries, alerts for admins.
class Push {
  String? _token;
  bool _started = false;
  final _subs = <StreamSubscription<dynamic>>[];

  static bool get _phone => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  static String get _appId => Platform.isIOS ? _iosAppId : _androidAppId;
  static bool get configured => _phone && [_apiKey, _senderId, _projectId, _appId].every((v) => v.isNotEmpty);

  /// Asks to show notifications and registers this phone for the signed-in laundry.
  Future<void> start() async {
    if (_started || !configured) return;
    _started = true;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: _apiKey,
            appId: _appId,
            messagingSenderId: _senderId,
            projectId: _projectId,
            iosBundleId: 'com.elaundrysewa.elaundrySewa',
          ),
        );
      }
      final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      for (final c in [newOrdersChannel, orderUpdatesChannel, offersChannel, alertsChannel]) {
        await android?.createNotificationChannel(c);
      }
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
        onDidReceiveNotificationResponse: (r) {
          if (r.payload case final p?) notes.openFromPush(Map<String, dynamic>.from(jsonDecode(p) as Map));
        },
      );
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        _started = false;
        return;
      }
      // The token API is what the server's FCM HTTP v1 sender uses. Its replacement,
      // registration by installation id, needs a different server call.
      _subs
        // ignore: deprecated_member_use
        ..add(messaging.onTokenRefresh.listen(_register))
        ..add(FirebaseMessaging.onMessage.listen(_whileOpen))
        ..add(FirebaseMessaging.onMessageOpenedApp.listen(_opened));
      final first = await messaging.getInitialMessage();
      if (first != null) _opened(first);
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) await _register(token);
    } on Exception catch (e) {
      // On iPhone the token can come later, through onTokenRefresh.
      debugPrint('Push notifications are not available: $e');
    }
  }

  Future<void> _register(String token) async {
    _token = token;
    try {
      await api.post('devices', {'token': token, 'platform': Platform.isIOS ? 'ios' : 'android'});
    } on ApiException catch (e) {
      debugPrint('Could not register for push notifications: $e');
    }
  }

  final _local = FlutterLocalNotificationsPlugin();

  /// Phones don't show pushes while the app is open, so order updates are shown here. New orders have their own in-app alert,
  /// and offers wait in the notification centre.
  void _whileOpen(RemoteMessage message) {
    notes.received();
    final type = message.data['type'];
    if (type == 'new_order') return jobAlerts.check().ignore();
    final n = message.notification;
    if (n == null || type == 'offer') return;
    final channel = type == 'order' ? orderUpdatesChannel : alertsChannel;
    _local
        .show(
          id: message.hashCode & 0x7fffffff,
          title: n.title,
          body: n.body,
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(channel.id, channel.name, channelDescription: channel.description, importance: channel.importance, styleInformation: BigTextStyleInformation(n.body ?? '')),
            iOS: const DarwinNotificationDetails(),
          ),
          payload: jsonEncode(message.data),
        )
        .ignore();
  }

  void _opened(RemoteMessage message) {
    if (message.data['type'] == 'new_order') jobAlerts.openNew();
    notes.openFromPush(message.data);
  }

  /// Stops this phone's alerts. [tellServer] is false when the server already signed the account out.
  Future<void> stop({bool tellServer = true}) async {
    if (!_started) return;
    _started = false;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    final token = _token;
    _token = null;
    try {
      if (token != null && tellServer && session.account != null) await api.post('devices/remove', {'token': token});
    } on ApiException {
      // Signing out must work offline. The server forgets the token once the next sign-in takes it.
    }
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } on Exception {
      // Nothing to delete.
    }
  }
}
