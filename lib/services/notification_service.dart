import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/alert_model.dart';
import '../utils/time_formatter.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init({bool requestPermission = true}) async {
    if (_initialized) return;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: android);
      await _notifications.initialize(settings: settings);

      const channel = AndroidNotificationChannel(
        'wildlife_threat_alerts',
        'Wildlife Threat Alerts',
        description: 'Real-time wildlife and threat detections',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );
      await _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(channel);
      if (requestPermission) {
        await _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  Future<void> showThreatAlert(WildlifeAlert alert) async {
    if (!_initialized) return;
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'wildlife_threat_alerts',
          'Wildlife Threat Alerts',
          channelDescription: 'Real-time wildlife and threat detections',
          importance: Importance.max,
          priority: Priority.max,
          visibility: NotificationVisibility.public,
          playSound: true,
          enableVibration: true,
          fullScreenIntent: false,
          category: AndroidNotificationCategory.alarm,
        ),
      );
      await _notifications.show(
        id: alert.id,
        title: '⚠️ ${alert.threatLabel} (${alert.confidencePercent}%)',
        body:
            '${alert.cameraId} • ${formatAlertTimestampIst(alert.timestamp.toIso8601String())}',
        notificationDetails: details,
      );
    } catch (_) {}
  }
}
