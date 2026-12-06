import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';
import '../models/alert_model.dart';
import '../utils/time_formatter.dart';
import 'live_camera_screen.dart';

class AlertDetailScreen extends StatelessWidget {
  const AlertDetailScreen({super.key, required this.alert});

  final WildlifeAlert alert;

  Color get _severityColor {
    switch (alert.severity) {
      case AlertSeverity.high:
        return const Color(0xFFE24B5B);
      case AlertSeverity.medium:
        return const Color(0xFFF07832);
      case AlertSeverity.low:
        return const Color(0xFFE5AB42);
    }
  }

  String get _severityLabel => switch (alert.severity) {
    AlertSeverity.high => 'HIGH SEVERITY',
    AlertSeverity.medium => 'MEDIUM SEVERITY',
    AlertSeverity.low => 'LOW SEVERITY',
  };

  Future<void> _openLocation(BuildContext context) async {
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '${alert.lat},${alert.lon}',
    });
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open Google Maps.')),
        );
      }
    } on Exception catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open location: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final severityColor = _severityColor;
    return Scaffold(
      appBar: AppBar(title: const Text('Alert Details')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Image.network(
                  ApiConfig.resolveImageUrl(alert.imagePath),
                  headers: ApiConfig.imageHeaders,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: const Color(0xFF19221C),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.broken_image_outlined,
                      size: 56,
                      color: Colors.white38,
                    ),
                  ),
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const ColoredBox(
                      color: Color(0xFF19221C),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  alert.threatLabel,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: severityColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _severityLabel,
                  style: TextStyle(
                    color: severityColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Detection confidence',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              Text(
                '${alert.confidencePercent}%',
                style: TextStyle(
                  color: severityColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: alert.confidence,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: severityColor,
            backgroundColor: const Color(0xFF2D3B31),
          ),
          const SizedBox(height: 22),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FORENSIC METADATA',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: Colors.white60, letterSpacing: 1.1),
                  ),
                  const SizedBox(height: 14),
                  _MetadataRow(label: 'Alert ID', value: '${alert.id}'),
                  _MetadataRow(label: 'Camera ID', value: alert.cameraId),
                  _MetadataRow(
                    label: 'Timestamp',
                    value: formatAlertTimestampIst(
                      alert.timestamp.toIso8601String(),
                    ),
                  ),
                  _MetadataRow(label: 'Latitude', value: '${alert.lat}'),
                  _MetadataRow(label: 'Longitude', value: '${alert.lon}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _openLocation(context),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Google Maps'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            LiveCameraScreen(cameraId: alert.cameraId),
                      ),
                    );
                  },
                  icon: const Icon(Icons.videocam_rounded),
                  label: const Text('See Live Camera'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF55D68B),
                    side: const BorderSide(color: Color(0xFF55D68B)),
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 94,
            child: Text(label, style: const TextStyle(color: Colors.white60)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
