import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../services/alert_api_service.dart';

class LiveCameraScreen extends StatefulWidget {
  const LiveCameraScreen({super.key, required this.cameraId});

  final String cameraId;

  @override
  State<LiveCameraScreen> createState() => _LiveCameraScreenState();
}

class _LiveCameraScreenState extends State<LiveCameraScreen>
    with SingleTickerProviderStateMixin {
  late final http.Client _client;
  late final AlertApiService _apiService;
  Timer? _fpsTimer;
  Timer? _retryTimer;
  Timer? _pollTimer;
  late final AnimationController _pulseController;
  Uint8List? _frameBytes;
  bool _paused = false;
  bool _offline = false;
  bool _isPolling = false;
  bool _disposed = false;
  int _framesThisSecond = 0;
  int _fps = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _client = http.Client();
    _apiService = AlertApiService(client: _client);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _fpsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _fps = _framesThisSecond;
        _framesThisSecond = 0;
      });
    });
    _poll();
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _pollTimer?.cancel();
    _fpsTimer?.cancel();
    _pulseController.dispose();
    _apiService.close();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_disposed || _paused || _isPolling) return;
    _isPolling = true;
    final requestTimer = Stopwatch()..start();
    try {
      final result = await _apiService.fetchCameraSnapshot(
        widget.cameraId,
        client: _client,
      );
      if (_disposed) return;
      if (result.isOffline) {
        setState(() {
          _offline = true;
          _error = null;
        });
        _scheduleOfflineRetry();
      } else {
        final bytes = Uint8List.fromList(result.bytes ?? const []);
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        frame.image.dispose();
        codec.dispose();
        if (_disposed) return;
        setState(() {
          _offline = false;
          _error = null;
          _frameBytes = bytes;
          _framesThisSecond++;
        });
        _retryTimer?.cancel();
        final cooldown =
            requestTimer.elapsed < const Duration(milliseconds: 500)
            ? const Duration(milliseconds: 150)
            : const Duration(milliseconds: 250);
        _scheduleNextPoll(cooldown);
      }
    } on Exception catch (error) {
      if (_disposed) return;
      setState(() {
        _offline = true;
        _error = error.toString();
      });
      _scheduleOfflineRetry();
    } finally {
      _isPolling = false;
    }
  }

  void _scheduleOfflineRetry() {
    _retryTimer?.cancel();
    _pollTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 2), () {
      if (!_disposed && !_paused) _poll();
    });
  }

  void _scheduleNextPoll(Duration cooldown) {
    _pollTimer?.cancel();
    _pollTimer = Timer(cooldown, () {
      if (!_disposed && !_paused) _poll();
    });
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _retryTimer?.cancel();
      _pollTimer?.cancel();
    } else {
      _poll();
    }
  }

  void _retryNow() {
    _retryTimer?.cancel();
    _pollTimer?.cancel();
    _poll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Live — ${widget.cameraId}',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF19221C),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF2D3B31)),
              ),
              child: Row(
                children: [
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, child) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (_offline
                                    ? const Color(0xFFE24B5B)
                                    : const Color(0xFF55D68B))
                                .withValues(
                                  alpha: 0.35 + _pulseController.value * 0.65,
                                ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _offline ? 'OFFLINE' : 'LIVE',
                        style: TextStyle(
                          color: _offline
                              ? const Color(0xFFFF7884)
                              : const Color(0xFF86E5A8),
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.cameraId,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '$_fps FPS',
                    style: const TextStyle(color: Colors.white60),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _togglePause,
                    icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                    label: Text(_paused ? 'Resume' : 'Pause'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: _offline
                    ? Container(
                        width: double.infinity,
                        color: const Color(0xFF19221C),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.videocam_off_outlined,
                              size: 52,
                              color: Colors.white38,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Camera Offline',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'waiting for live edge feed from ${widget.cameraId}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white54),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFFFF7884),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: _paused ? null : _retryNow,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry Now'),
                            ),
                          ],
                        ),
                      )
                    : _frameBytes == null
                    ? const ColoredBox(
                        color: Color(0xFF19221C),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : InteractiveViewer(
                        minScale: 1,
                        maxScale: 5,
                        child: Image.memory(
                          _frameBytes!,
                          gaplessPlayback: true,
                          fit: BoxFit.contain,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
