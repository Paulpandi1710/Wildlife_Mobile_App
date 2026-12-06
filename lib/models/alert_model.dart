import 'package:intl/intl.dart';

enum AlertSeverity { high, medium, low }

class WildlifeAlert {
  const WildlifeAlert({
    required this.id,
    required this.timestamp,
    required this.cameraId,
    required this.lat,
    required this.lon,
    required this.baseCategory,
    required this.threatLabel,
    required this.confidence,
    required this.imagePath,
  });

  final int id;
  final DateTime timestamp;
  final String cameraId;
  final double lat;
  final double lon;
  final String baseCategory;
  final String threatLabel;
  final double confidence;
  final String imagePath;

  factory WildlifeAlert.fromJson(Map<String, dynamic> json) {
    return WildlifeAlert(
      id: _asInt(json['id'], 'id'),
      timestamp: _asDateTime(json['timestamp']),
      cameraId: _asString(json['camera_id'], 'camera_id'),
      lat: _asDouble(json['lat'], 'lat'),
      lon: _asDouble(json['lon'], 'lon'),
      baseCategory: _asString(json['base_category'], 'base_category'),
      threatLabel: _asString(json['threat_label'], 'threat_label'),
      confidence: _asDouble(json['confidence'], 'confidence').clamp(0, 1),
      imagePath: _asString(json['image_path'], 'image_path'),
    );
  }

  int get confidencePercent => (confidence * 100).round();

  String get formattedTime =>
      DateFormat('MMM d, yyyy • HH:mm').format(timestamp.toLocal());

  AlertSeverity get severity {
    if (baseCategory.toLowerCase() == 'person') {
      return AlertSeverity.high;
    }
    if (baseCategory.toLowerCase() == 'vehicle') {
      return AlertSeverity.medium;
    }
    if (baseCategory.toLowerCase() == 'animal') {
      return _isGenericAnimal ? AlertSeverity.low : AlertSeverity.medium;
    }
    return AlertSeverity.low;
  }

  bool get isGenericAnimal =>
      baseCategory.toLowerCase() == 'animal' && _isGenericAnimal;

  bool get _isGenericAnimal {
    final normalizedLabel = threatLabel.trim().toLowerCase();
    return normalizedLabel == 'animal detected' ||
        normalizedLabel == 'animal' ||
        normalizedLabel.isEmpty;
  }

  static int _asInt(dynamic value, String field) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw FormatException('Alert field "$field" must be an integer.');
  }

  static double _asDouble(dynamic value, String field) {
    if (value is num) return value.toDouble();
    throw FormatException('Alert field "$field" must be a number.');
  }

  static String _asString(dynamic value, String field) {
    if (value is String) return value;
    throw FormatException('Alert field "$field" must be a string.');
  }

  static DateTime _asDateTime(dynamic value) {
    if (value is String) {
      var normalized = value.trim();
      final timeSeparator = normalized.indexOf('T');
      if (timeSeparator >= 0) {
        final timePortion = normalized.substring(timeSeparator + 1);
        final hasOffset =
            timePortion.endsWith('Z') ||
            timePortion.contains('+') ||
            timePortion.contains('-');
        if (!hasOffset) normalized = '${normalized}Z';
      }
      final parsed = DateTime.tryParse(normalized);
      if (parsed != null) return parsed;
    }
    throw const FormatException(
      'Alert field "timestamp" must be a valid ISO-8601 string.',
    );
  }
}
