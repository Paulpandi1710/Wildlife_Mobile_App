import 'dart:async';
import 'dart:convert';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/alert_model.dart';
import 'notification_service.dart';

class BackgroundMonitorService {
  BackgroundMonitorService._();

  static final BackgroundMonitorService instance = BackgroundMonitorService._();

  static const _baseUrlKey = 'wildlife_base_url';
  static const _apiKeyKey = 'wildlife_api_key';
  static const _lastAlertIdKey = 'wildlife_last_notified_alert_id';

  Future<void> init() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'wildlife_bg_monitor',
        channelName: 'Background Monitoring Service',
        channelDescription: 'Silent wildlife alert monitoring',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        playSound: false,
        enableVibration: false,
        onlyAlertOnce: true,
        showWhen: false,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(5000),
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
    FlutterForegroundTask.initCommunicationPort();
    await syncConfig(
      baseUrl: ApiConfig.baseUrl,
      apiKey: ApiConfig.apiKey,
      lastAlertId: ApiConfig.lastNotifiedAlertId,
    );
  }

  Future<bool> isRunning() => FlutterForegroundTask.isRunningService;

  Future<bool> startMonitoring({
    required String baseUrl,
    required String apiKey,
    required int lastAlertId,
  }) async {
    await syncConfig(
      baseUrl: baseUrl,
      apiKey: apiKey,
      lastAlertId: lastAlertId,
    );
    if (await isRunning()) return true;

    final result = await FlutterForegroundTask.startService(
      serviceTypes: [ForegroundServiceTypes.dataSync],
      notificationTitle: 'Wildlife Monitor Active',
      notificationText: 'Monitoring forest edge cameras in background',
      callback: startWildlifeBackgroundCallback,
    );
    return result is ServiceRequestSuccess;
  }

  Future<void> stopMonitoring() async {
    if (await isRunning()) {
      await FlutterForegroundTask.stopService();
    }
  }

  Future<void> syncConfig({
    String? baseUrl,
    String? apiKey,
    int? lastAlertId,
  }) async {
    if (baseUrl != null) {
      await FlutterForegroundTask.saveData(key: _baseUrlKey, value: baseUrl);
    }
    if (apiKey != null) {
      await FlutterForegroundTask.saveData(key: _apiKeyKey, value: apiKey);
    }
    if (lastAlertId != null) {
      await FlutterForegroundTask.saveData(
        key: _lastAlertIdKey,
        value: lastAlertId,
      );
    }
  }
}

@pragma('vm:entry-point')
void startWildlifeBackgroundCallback() {
  FlutterForegroundTask.setTaskHandler(WildlifeAlertTaskHandler());
}

class WildlifeAlertTaskHandler extends TaskHandler {
  WildlifeAlertTaskHandler() : _client = http.Client();

  static const _baseUrlKey = 'wildlife_base_url';
  static const _apiKeyKey = 'wildlife_api_key';
  static const _lastAlertIdKey = 'wildlife_last_notified_alert_id';

  final http.Client _client;
  bool _isPolling = false;
  bool _isDestroyed = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await NotificationService.instance.init(requestPermission: false);
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    unawaited(_pollAlerts());
  }

  Future<void> _pollAlerts() async {
    if (_isPolling || _isDestroyed) return;
    _isPolling = true;
    try {
      final baseUrl =
          await FlutterForegroundTask.getData<String>(key: _baseUrlKey) ?? '';
      if (baseUrl.trim().isEmpty) return;

      final apiKey =
          await FlutterForegroundTask.getData<String>(key: _apiKeyKey) ?? '';
      final lastAlertId =
          await FlutterForegroundTask.getData<int>(key: _lastAlertIdKey) ?? 0;
      final root = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
      final uri = Uri.parse('$root/api/alerts');
      final response = await _client
          .get(
            uri,
            headers: {
              'X-API-Key': apiKey,
              'ngrok-skip-browser-warning': '1',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 4));
      if (response.statusCode < 200 || response.statusCode >= 300) return;

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) return;
      final alerts = <WildlifeAlert>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          try {
            alerts.add(WildlifeAlert.fromJson(item));
          } on FormatException {
            continue;
          }
        }
      }

      if (alerts.isEmpty) return;
      final newestId = alerts
          .map((alert) => alert.id)
          .reduce((left, right) => left > right ? left : right);
      if (lastAlertId == 0) {
        await _saveLatestId(newestId);
        return;
      }

      final newAlerts = alerts
          .where((alert) => alert.id > lastAlertId)
          .toList(growable: false);
      if (newAlerts.isEmpty) return;

      final newestAlert = newAlerts.reduce(
        (left, right) => left.id > right.id ? left : right,
      );
      await _saveLatestId(newestAlert.id);
      if (_isDestroyed) return;
      await NotificationService.instance.showThreatAlert(newestAlert);
      FlutterForegroundTask.sendDataToMain({'latestAlertId': newestAlert.id});
    } catch (_) {
      // Temporary network or malformed-response errors should not stop polling.
    } finally {
      _isPolling = false;
    }
  }

  Future<void> _saveLatestId(int alertId) async {
    await FlutterForegroundTask.saveData(key: _lastAlertIdKey, value: alertId);
    await ApiConfig.saveConfig(lastNotifiedId: alertId);
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _isDestroyed = true;
    _client.close();
  }
}
