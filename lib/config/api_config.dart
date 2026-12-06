import 'package:shared_preferences/shared_preferences.dart';

class ApiConfig {
  ApiConfig._();

  static String baseUrl = 'http://10.0.2.2:8000';
  static String apiKey = 'WILDLIFE_GUARD_2026_SECRET';
  static int clearedUpToAlertId = 0;
  static bool backgroundWatchEnabled = false;
  static int lastNotifiedAlertId = 0;

  static Map<String, String> get defaultHeaders => {
    'ngrok-skip-browser-warning': '1',
    'Accept': 'application/json',
    'X-API-Key': apiKey,
  };

  static Map<String, String> get imageHeaders => {
    'ngrok-skip-browser-warning': '1',
    'X-API-Key': apiKey,
  };

  static Future<void> loadSavedConfig() async {
    final preferences = await SharedPreferences.getInstance();
    baseUrl =
        preferences.getString('wildlife_api_url') ?? 'http://10.0.2.2:8000';
    apiKey =
        preferences.getString('wildlife_api_key') ??
        'WILDLIFE_GUARD_2026_SECRET';
    clearedUpToAlertId =
        preferences.getInt('wildlife_cleared_up_to_alert_id') ?? 0;
    backgroundWatchEnabled =
        preferences.getBool('wildlife_background_watch_enabled') ?? false;
    lastNotifiedAlertId =
        preferences.getInt('wildlife_last_notified_alert_id') ?? 0;
  }

  static Future<void> saveConfig({
    String? url,
    String? key,
    int? clearedId,
    bool? backgroundWatch,
    int? lastNotifiedId,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    if (url != null) {
      baseUrl = url;
      await preferences.setString('wildlife_api_url', url);
    }
    if (key != null) {
      apiKey = key;
      await preferences.setString('wildlife_api_key', key);
    }
    if (clearedId != null) {
      clearedUpToAlertId = clearedId;
      await preferences.setInt('wildlife_cleared_up_to_alert_id', clearedId);
    }
    if (backgroundWatch != null) {
      backgroundWatchEnabled = backgroundWatch;
      await preferences.setBool(
        'wildlife_background_watch_enabled',
        backgroundWatch,
      );
    }
    if (lastNotifiedId != null) {
      lastNotifiedAlertId = lastNotifiedId;
      await preferences.setInt(
        'wildlife_last_notified_alert_id',
        lastNotifiedId,
      );
    }
  }

  static String resolveImageUrl(String imagePath) {
    final path = imagePath.trim();
    final parsedPath = Uri.tryParse(path);
    if (parsedPath != null &&
        (parsedPath.scheme == 'http' || parsedPath.scheme == 'https') &&
        parsedPath.host.isNotEmpty) {
      return path;
    }

    final normalizedBase = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final normalizedPath = path.replaceFirst(RegExp(r'^/+'), '');
    return '$normalizedBase/$normalizedPath';
  }
}
