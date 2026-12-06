import 'package:material_ui/material_ui.dart';

import '../config/api_config.dart';
import '../models/alert_model.dart';
import '../screens/alert_detail_screen.dart';
import '../screens/live_camera_screen.dart';
import '../utils/time_formatter.dart';

class AlertCard extends StatelessWidget {
  const AlertCard({super.key, required this.alert});

  final WildlifeAlert alert;

  Color get _accent {
    switch (alert.baseCategory.toLowerCase()) {
      case 'person':
        return const Color(0xFFE24B5B);
      case 'vehicle':
        return const Color(0xFFF07832);
      case 'animal':
        return alert.isGenericAnimal
            ? const Color(0xFFE5AB42)
            : const Color(0xFF39B982);
      default:
        return const Color(0xFF809087);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AlertDetailScreen(alert: alert),
            ),
          );
        },
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(width: 4, color: accent),
              SizedBox(
                width: 104,
                child: Image.network(
                  ApiConfig.resolveImageUrl(alert.imagePath),
                  headers: ApiConfig.imageHeaders,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: const Color(0xFF202C24),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white38,
                      size: 30,
                    ),
                  ),
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      color: const Color(0xFF202C24),
                      alignment: Alignment.center,
                      child: const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  },
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _Badge(
                          label: alert.baseCategory.toUpperCase(),
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        alert.threatLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.verified_outlined,
                            size: 15,
                            color: accent,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${alert.confidencePercent}% confidence',
                            style: TextStyle(color: accent, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        alert.cameraId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: Colors.white70),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatAlertTimestampIst(
                          alert.timestamp.toIso8601String(),
                        ),
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: Colors.white54),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    LiveCameraScreen(cameraId: alert.cameraId),
                              ),
                            );
                          },
                          icon: const Icon(
                            Icons.videocam_rounded,
                            size: 17,
                            color: Color(0xFF55D68B),
                          ),
                          label: const Text(
                            'See Live',
                            style: TextStyle(color: Color(0xFF55D68B)),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF55D68B)),
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(right: 10),
                child: Icon(Icons.chevron_right, color: Colors.white38),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          letterSpacing: 0.6,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
