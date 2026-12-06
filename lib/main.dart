import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:material_ui/material_ui.dart';

import 'config/api_config.dart';
import 'screens/dashboard_screen.dart';
import 'services/background_monitor_service.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiConfig.loadSavedConfig();
  await NotificationService.instance.init();
  await BackgroundMonitorService.instance.init();
  if (ApiConfig.backgroundWatchEnabled) {
    final started = await BackgroundMonitorService.instance.startMonitoring(
      baseUrl: ApiConfig.baseUrl,
      apiKey: ApiConfig.apiKey,
      lastAlertId: ApiConfig.lastNotifiedAlertId,
    );
    if (!started) {
      await ApiConfig.saveConfig(backgroundWatch: false);
    }
  }
  runApp(const WildlifeAlertApp());
}

class WildlifeAlertApp extends StatelessWidget {
  const WildlifeAlertApp({super.key});

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFF101713);
    const surface = Color(0xFF19221C);
    const accent = Color(0xFF7BC67E);

    return MaterialApp(
      title: 'Wildlife Threat Monitor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        colorScheme: const ColorScheme.dark(
          primary: accent,
          secondary: Color(0xFFB4D7B5),
          surface: surface,
          error: Color(0xFFFF6B6B),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: background,
          foregroundColor: Colors.white,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF2D3B31)),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: surface,
          selectedColor: const Color(0xFF29402E),
          side: const BorderSide(color: Color(0xFF35463A)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          labelStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      home: const WithForegroundTask(child: DashboardScreen()),
    );
  }
}
