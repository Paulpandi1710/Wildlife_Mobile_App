import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:material_ui/material_ui.dart';

import '../config/api_config.dart';
import '../models/alert_model.dart';
import '../models/camera_status.dart';
import '../services/alert_api_service.dart';
import '../services/background_monitor_service.dart';
import '../services/notification_service.dart';
import '../widgets/alert_card.dart';
import 'live_camera_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final AlertApiService _apiService = AlertApiService();
  final Set<String> _filters = {'All'};
  List<WildlifeAlert> _alerts = [];
  String? _error;
  Timer? _pollTimer;
  Future<void>? _refreshInProgress;
  bool _isLoading = true;
  bool _isDeleting = false;
  bool _isConnected = false;
  bool _autoRefresh = true;
  bool _backgroundWatchEnabled = ApiConfig.backgroundWatchEnabled;
  int? _lastSeenAlertId = ApiConfig.lastNotifiedAlertId > 0
      ? ApiConfig.lastNotifiedAlertId
      : null;

  @override
  void initState() {
    super.initState();
    FlutterForegroundTask.addTaskDataCallback(_handleTaskData);
    _refresh();
    _setPolling(_autoRefresh);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    FlutterForegroundTask.removeTaskDataCallback(_handleTaskData);
    _apiService.close();
    super.dispose();
  }

  void _setPolling(bool enabled) {
    _pollTimer?.cancel();
    if (enabled) {
      _pollTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _refresh(isBackgroundPoll: true),
      );
    }
  }

  Future<void> _setBackgroundWatch(bool enabled) async {
    if (!enabled) {
      setState(() => _backgroundWatchEnabled = false);
      await ApiConfig.saveConfig(backgroundWatch: false);
      await BackgroundMonitorService.instance.stopMonitoring();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Background alerts stopped')),
        );
      }
      return;
    }

    final permission =
        await FlutterForegroundTask.requestNotificationPermission();
    if (permission != NotificationPermission.granted) {
      if (!mounted) return;
      setState(() => _backgroundWatchEnabled = false);
      await ApiConfig.saveConfig(backgroundWatch: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Allow notifications to enable background alerts.'),
        ),
      );
      return;
    }

    final currentHighestId = _alerts.isEmpty
        ? ApiConfig.lastNotifiedAlertId
        : _alerts
              .map((alert) => alert.id)
              .reduce((left, right) => left > right ? left : right);
    if (currentHighestId > ApiConfig.lastNotifiedAlertId) {
      await ApiConfig.saveConfig(lastNotifiedId: currentHighestId);
    }
    await BackgroundMonitorService.instance.syncConfig(
      baseUrl: ApiConfig.baseUrl,
      apiKey: ApiConfig.apiKey,
      lastAlertId: currentHighestId,
    );
    final started = await BackgroundMonitorService.instance.startMonitoring(
      baseUrl: ApiConfig.baseUrl,
      apiKey: ApiConfig.apiKey,
      lastAlertId: currentHighestId,
    );
    if (!mounted) return;
    setState(() => _backgroundWatchEnabled = started);
    await ApiConfig.saveConfig(backgroundWatch: started);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          started
              ? 'Background & lock-screen alerts active'
              : 'Could not start background monitoring',
        ),
      ),
    );
  }

  Future<void> _refresh({bool isBackgroundPoll = false}) {
    if (_isDeleting) return Future<void>.value();
    final inProgress = _refreshInProgress;
    if (inProgress != null) return inProgress;

    final refresh = _performRefresh(isBackgroundPoll: isBackgroundPoll);
    _refreshInProgress = refresh;
    return refresh.whenComplete(() {
      if (identical(_refreshInProgress, refresh)) {
        _refreshInProgress = null;
      }
    });
  }

  void _handleTaskData(Object data) {
    if (data is! Map || data['latestAlertId'] is! int || !mounted) {
      return;
    }
    final latestAlertId = data['latestAlertId'] as int;
    if ((_lastSeenAlertId ?? 0) >= latestAlertId) return;
    setState(() {
      _lastSeenAlertId = latestAlertId;
    });
    unawaited(ApiConfig.saveConfig(lastNotifiedId: latestAlertId));
    unawaited(
      BackgroundMonitorService.instance.syncConfig(lastAlertId: latestAlertId),
    );
    unawaited(_refresh());
  }

  Future<void> _performRefresh({bool isBackgroundPoll = false}) async {
    try {
      final alerts = await _apiService.fetchAlerts();
      final latestId = alerts.isEmpty
          ? null
          : alerts
                .map((alert) => alert.id)
                .reduce((left, right) => left > right ? left : right);
      final newAlerts = _lastSeenAlertId == null
          ? <WildlifeAlert>[]
          : alerts
                .where((alert) => alert.id > _lastSeenAlertId!)
                .toList(growable: false);
      final shouldNotify = isBackgroundPoll && newAlerts.isNotEmpty;
      final shouldSaveNotificationId =
          latestId != null &&
          !_backgroundWatchEnabled &&
          latestId > ApiConfig.lastNotifiedAlertId;

      if (!mounted) return;
      setState(() {
        _alerts = alerts;
        _error = null;
        _isConnected = true;
        _isLoading = false;
        if (latestId != null &&
            (_lastSeenAlertId == null || latestId > _lastSeenAlertId!)) {
          _lastSeenAlertId = latestId;
        }
      });
      if (latestId != null) {
        if (shouldSaveNotificationId &&
            latestId > ApiConfig.lastNotifiedAlertId) {
          await ApiConfig.saveConfig(lastNotifiedId: latestId);
        }
        if (!_backgroundWatchEnabled) {
          await BackgroundMonitorService.instance.syncConfig(
            lastAlertId: ApiConfig.lastNotifiedAlertId,
          );
        }
      }
      if (shouldNotify && mounted) {
        final newestAlert = newAlerts.reduce(
          (left, right) => left.id > right.id ? left : right,
        );
        if (!_backgroundWatchEnabled) {
          await NotificationService.instance.showThreatAlert(newestAlert);
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('New wildlife alert detected.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _isConnected = false;
        _isLoading = false;
      });
    }
  }

  Future<void> _showSettings() async {
    final urlController = TextEditingController(text: ApiConfig.baseUrl);
    final apiKeyController = TextEditingController(text: ApiConfig.apiKey);
    String? testMessage;
    bool testing = false;
    bool obscureApiKey = true;
    var testSucceeded = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Backend Settings'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('FastAPI server base URL'),
                const SizedBox(height: 10),
                TextField(
                  controller: urlController,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    hintText: 'https://your-server.example',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('API Key'),
                const SizedBox(height: 10),
                TextField(
                  controller: apiKeyController,
                  obscureText: obscureApiKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: obscureApiKey ? 'Show API key' : 'Hide API key',
                      onPressed: () =>
                          setDialogState(() => obscureApiKey = !obscureApiKey),
                      icon: Icon(
                        obscureApiKey ? Icons.visibility : Icons.visibility_off,
                      ),
                    ),
                  ),
                ),
                if (testMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    testMessage!,
                    style: TextStyle(
                      color: testSucceeded
                          ? const Color(0xFF7BC67E)
                          : Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                const Divider(),
                const SizedBox(height: 10),
                const Text(
                  'DANGER ZONE',
                  style: TextStyle(
                    color: Color(0xFFFF7884),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: testing
                      ? null
                      : () async {
                          Navigator.pop(dialogContext);
                          await _confirmPurgeServerDatabase();
                        },
                  icon: const Icon(
                    Icons.delete_forever_outlined,
                    color: Color(0xFFFF7884),
                  ),
                  label: const Text(
                    'Purge Server Database',
                    style: TextStyle(color: Color(0xFFFF7884)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: testing ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              onPressed: testing
                  ? null
                  : () async {
                      setDialogState(() {
                        testing = true;
                        testMessage = null;
                        testSucceeded = false;
                      });
                      try {
                        final alerts = await _apiService.fetchAlerts(
                          baseUrl: urlController.text,
                          apiKey: apiKeyController.text,
                        );
                        setDialogState(() {
                          testing = false;
                          testSucceeded = true;
                          testMessage =
                              'Connection successful (${alerts.length} alerts).';
                        });
                      } on Exception catch (error) {
                        setDialogState(() {
                          testing = false;
                          testSucceeded = false;
                          testMessage = error.toString();
                        });
                      }
                    },
              child: testing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Test'),
            ),
            FilledButton(
              onPressed: testing
                  ? null
                  : () async {
                      final candidate = urlController.text.trim();
                      final uri = Uri.tryParse(candidate);
                      if (uri == null ||
                          (uri.scheme != 'http' && uri.scheme != 'https') ||
                          uri.host.isEmpty) {
                        setDialogState(() {
                          testSucceeded = false;
                          testMessage =
                              'Enter a valid HTTP or HTTPS server URL.';
                        });
                        return;
                      }
                      ApiConfig.baseUrl = candidate.replaceFirst(
                        RegExp(r'/+$'),
                        '',
                      );
                      ApiConfig.apiKey = apiKeyController.text.trim();
                      await ApiConfig.saveConfig(
                        url: ApiConfig.baseUrl,
                        key: ApiConfig.apiKey,
                        clearedId: ApiConfig.clearedUpToAlertId,
                      );
                      await BackgroundMonitorService.instance.syncConfig(
                        baseUrl: ApiConfig.baseUrl,
                        apiKey: ApiConfig.apiKey,
                      );
                      if (!dialogContext.mounted) return;
                      PaintingBinding.instance.imageCache.clear();
                      PaintingBinding.instance.imageCache.clearLiveImages();
                      Navigator.pop(dialogContext);
                      _refresh();
                    },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    urlController.dispose();
    apiKeyController.dispose();
  }

  Future<void> _confirmPurgeServerDatabase() async {
    if (_isDeleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Purge Server Database?'),
        content: const Text(
          'This permanently deletes every alert log and cropped evidence image '
          'from the central server. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB3261E),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _deleteAllRecords();
    }
  }

  Future<void> _deleteAllRecords() async {
    if (_isDeleting) return;
    setState(() => _isDeleting = true);
    try {
      final pendingRefresh = _refreshInProgress;
      if (pendingRefresh != null) await pendingRefresh;

      final result = await _apiService.deleteAllAlerts();
      if (!mounted) return;
      setState(() {
        _alerts = [];
        _lastSeenAlertId = null;
        _error = null;
      });
      ApiConfig.clearedUpToAlertId = 0;
      await ApiConfig.saveConfig(clearedId: 0);

      await _performRefresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Cleared ${result['deleted_records']} records and '
              '${result['deleted_files']} images',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _isConnected = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Could not clear alerts: $error')),
        );
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  Future<void> _confirmClearMobileFeed() async {
    if (_alerts.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear Mobile Feed?'),
        content: const Text(
          'This hides existing alerts on this phone and clears local image '
          'cache. Central server database records and evidence photos will '
          'NOT be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear Feed'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final highestId = _alerts
        .map((alert) => alert.id)
        .reduce((left, right) => left > right ? left : right);
    ApiConfig.clearedUpToAlertId = highestId;
    await ApiConfig.saveConfig(clearedId: highestId);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    if (mounted) setState(() {});
  }

  Future<void> _showHiddenHistory() async {
    ApiConfig.clearedUpToAlertId = 0;
    await ApiConfig.saveConfig(clearedId: 0);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    if (mounted) setState(() {});
  }

  Future<void> _showCameras() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF19221C),
      builder: (sheetContext) {
        final controller = TextEditingController();
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<List<CameraStatus>>? camerasFuture;
            camerasFuture ??= _apiService.fetchCameras();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 16,
                  bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
                ),
                child: SizedBox(
                  height: 460,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Live Cameras',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: controller,
                              decoration: const InputDecoration(
                                hintText: 'Enter camera_id',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: () {
                              final cameraId = controller.text.trim();
                              if (cameraId.isEmpty) return;
                              Navigator.pop(sheetContext);
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      LiveCameraScreen(cameraId: cameraId),
                                ),
                              );
                            },
                            icon: const Icon(Icons.videocam),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: FutureBuilder<List<CameraStatus>>(
                          future: camerasFuture,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }
                            if (snapshot.hasError) {
                              return Center(
                                child: Text(
                                  snapshot.error.toString(),
                                  textAlign: TextAlign.center,
                                ),
                              );
                            }
                            final cameras = snapshot.data ?? const [];
                            if (cameras.isEmpty) {
                              return const Center(
                                child: Text('No cameras registered'),
                              );
                            }
                            return ListView.separated(
                              itemCount: cameras.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final camera = cameras[index];
                                return Card(
                                  child: ListTile(
                                    leading: Icon(
                                      Icons.videocam_outlined,
                                      color: camera.isLive
                                          ? const Color(0xFF55D68B)
                                          : Colors.white38,
                                    ),
                                    title: Text(camera.cameraId),
                                    subtitle: Text(
                                      camera.isLive
                                          ? 'LIVE • ${camera.secondsSinceLastFrame.toStringAsFixed(1)}s ago'
                                          : 'OFFLINE',
                                    ),
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: camera.isLive
                                            ? const Color(0xFF55D68B)
                                                  .withValues(alpha: 0.14)
                                            : Colors.white10,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        camera.isLive ? 'LIVE' : 'OFFLINE',
                                        style: TextStyle(
                                          color: camera.isLive
                                              ? const Color(0xFF55D68B)
                                              : Colors.white38,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    onTap: () {
                                      Navigator.pop(sheetContext);
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => LiveCameraScreen(
                                            cameraId: camera.cameraId,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _toggleFilter(String value) {
    setState(() {
      if (value == 'All') {
        _filters
          ..clear()
          ..add('All');
      } else {
        _filters.remove('All');
        if (_filters.contains(value)) {
          _filters.remove(value);
        } else {
          _filters.add(value);
        }
        if (_filters.isEmpty) _filters.add('All');
      }
    });
  }

  List<WildlifeAlert> get _visibleAlerts {
    final feedAlerts = _alerts
        .where((alert) => alert.id > ApiConfig.clearedUpToAlertId)
        .toList(growable: false);
    if (_filters.contains('All')) return feedAlerts;
    return feedAlerts
        .where((alert) => _filters.contains(_categoryLabel(alert.baseCategory)))
        .toList(growable: false);
  }

  String _categoryLabel(String category) {
    switch (category.toLowerCase()) {
      case 'person':
        return 'Person';
      case 'animal':
        return 'Animal';
      case 'vehicle':
        return 'Vehicle';
      default:
        return category;
    }
  }

  int _countFor(String category) => _alerts
      .where((alert) => alert.id > ApiConfig.clearedUpToAlertId)
      .where((alert) => _categoryLabel(alert.baseCategory) == category)
      .length;

  @override
  Widget build(BuildContext context) {
    final visibleAlerts = _visibleAlerts;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Wildlife Monitor',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _isConnected
                        ? const Color(0xFF55D68B)
                        : const Color(0xFFE24B5B),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _isConnected ? 'CONNECTED' : 'DISCONNECTED',
                  style: TextStyle(
                    color: _isConnected
                        ? const Color(0xFF73D89A)
                        : const Color(0xFFFF7884),
                    fontSize: 9,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Clear Mobile Feed',
            onPressed: _alerts.isEmpty ? null : _confirmClearMobileFeed,
            icon: const Icon(Icons.clear_all_rounded),
          ),
          IconButton(
            tooltip: 'Live cameras',
            onPressed: _showCameras,
            icon: const Icon(Icons.videocam_outlined),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Auto', style: TextStyle(fontSize: 10)),
                  SizedBox(
                    height: 34,
                    child: Switch(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      value: _autoRefresh,
                      onChanged: (enabled) {
                        setState(() => _autoRefresh = enabled);
                        _setPolling(enabled);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 4),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _backgroundWatchEnabled ? 'BG Watch ON' : 'BG Watch OFF',
                    style: const TextStyle(fontSize: 9),
                  ),
                  SizedBox(
                    height: 34,
                    child: Switch(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      value: _backgroundWatchEnabled,
                      onChanged: _setBackgroundWatch,
                    ),
                  ),
                ],
              ),
            ],
          ),
          IconButton(
            tooltip: 'Backend settings',
            onPressed: _showSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _buildSummary(),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'RECENT ACTIVITY',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(letterSpacing: 1.2, color: Colors.white70),
                  ),
                ),
                Text(
                  '${_alerts.where((alert) => alert.id > ApiConfig.clearedUpToAlertId).length} records',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: Colors.white54),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _buildFilters(),
            const SizedBox(height: 8),
            if (_isLoading && _alerts.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && _alerts.isEmpty)
              _buildErrorState()
            else if (visibleAlerts.isEmpty)
              _buildEmptyState()
            else ...[
              if (_error != null) _buildInlineError(),
              for (final alert in visibleAlerts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AlertCard(alert: alert),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    final visibleCount = _alerts
        .where((alert) => alert.id > ApiConfig.clearedUpToAlertId)
        .length;
    return Row(
      children: [
        Expanded(
          child: _SummaryTile(label: 'Total', count: visibleCount),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryTile(label: 'Person', count: _countFor('Person')),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryTile(label: 'Animal', count: _countFor('Animal')),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryTile(label: 'Vehicle', count: _countFor('Vehicle')),
        ),
      ],
    );
  }

  Widget _buildFilters() {
    const categories = ['All', 'Person', 'Animal', 'Vehicle'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final category in categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(category),
                selected: _filters.contains(category),
                onSelected: (_) => _toggleFilter(category),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: _StateMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Unable to reach the backend',
        message: _error ?? 'Check your connection and server URL.',
        actionLabel: 'Retry',
        onAction: _refresh,
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: ApiConfig.clearedUpToAlertId > 0
          ? Column(
              children: [
                const Icon(
                  Icons.visibility_off_outlined,
                  size: 46,
                  color: Colors.white38,
                ),
                const SizedBox(height: 14),
                Text(
                  'Hidden Mobile Feed',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Existing alerts are hidden only on this phone.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: Colors.white54),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _showHiddenHistory,
                  icon: const Icon(Icons.history),
                  label: const Text('Show Hidden History'),
                ),
              ],
            )
          : _StateMessage(
              icon: Icons.forest_outlined,
              title: 'No alerts yet',
              message: 'New detections will appear here as they arrive.',
              actionLabel: 'Refresh',
              onAction: _refresh,
            ),
    );
  }

  Widget _buildInlineError() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xFF3A2527),
        borderRadius: BorderRadius.circular(10),
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber, color: Color(0xFFFF7884)),
          title: Text(_error!, style: const TextStyle(fontSize: 12)),
          trailing: IconButton(
            tooltip: 'Retry',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ),
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 5),
        child: Column(
          children: [
            Text(
              '$count',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: Colors.white60),
            ),
          ],
        ),
      ),
    );
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 46, color: Colors.white38),
        const SizedBox(height: 14),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Colors.white54),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: onAction,
          icon: const Icon(Icons.refresh),
          label: Text(actionLabel),
        ),
      ],
    );
  }
}
