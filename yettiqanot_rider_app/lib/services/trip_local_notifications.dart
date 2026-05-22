import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'in_app_notification_store.dart';

/// Local OS notifications when an in-app active trip status changes.
/// No-op on web. Server push when the app is not running is a separate setup.
class TripLocalNotifications {
  TripLocalNotifications._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  static const String _channelId = 'trip_status_updates';
  static const String _channelName = 'Trip status';

  static const DarwinInitializationSettings _darwinInit =
      DarwinInitializationSettings(
    requestAlertPermission: false,
    requestSoundPermission: false,
    requestBadgePermission: false,
  );

  static bool get _supportedMobileOrDesktopDarwin {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  static Future<void> ensureInitialized() async {
    if (!_supportedMobileOrDesktopDarwin) return;
    if (_initialized) return;

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: _darwinInit,
        macOS: _darwinInit,
      ),
    );

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: 'Safar holati o‘zgarganda bildirishnoma.',
        importance: Importance.high,
      ),
    );

    _initialized = true;
  }

  /// Shows the system permission UI on Android 13+ and iOS where applicable.
  static Future<void> requestPermissions() async {
    if (!_supportedMobileOrDesktopDarwin) return;
    await ensureInitialized();

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();

    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await ios?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );

    final mac = _plugin.resolvePlatformSpecificImplementation<
        MacOSFlutterLocalNotificationsPlugin>();
    await mac?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  static Future<void> showTripStatusChanged({
    required String title,
    required String body,
    InAppNotificationStore? persistTo,
    required String tripId,
    bool showSystemNotification = true,
  }) async {
    if (persistTo != null) {
      final tid = tripId.trim();
      if (tid.isNotEmpty) {
        unawaited(
          persistTo.upsertTripStatus(
            tripId: tid,
            title: title,
            body: body,
          ),
        );
      }
    }
    if (!showSystemNotification || !_supportedMobileOrDesktopDarwin) return;
    await ensureInitialized();

    await _plugin.show(
      id: 9001,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Safar holati o‘zgarganda bildirishnoma.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
      ),
    );
  }
}
