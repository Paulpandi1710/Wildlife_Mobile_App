import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/alert_model.dart';
import '../models/camera_status.dart';

class SnapshotResult {
  const SnapshotResult({
    required this.isOffline,
    this.bytes,
    this.frameSequence,
  });

  final bool isOffline;
  final List<int>? bytes;
  final String? frameSequence;
}

class AlertApiException implements Exception {
  const AlertApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AlertApiService {
  AlertApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<WildlifeAlert>> fetchAlerts({
    String? baseUrl,
    String? apiKey,
  }) async {
    final root = (baseUrl ?? ApiConfig.baseUrl).trim().replaceFirst(
      RegExp(r'/+$'),
      '',
    );
    final uri = Uri.tryParse('$root/api/alerts');
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const AlertApiException('Enter a valid HTTP or HTTPS server URL.');
    }

    try {
      final response = await _client
          .get(uri, headers: _headers(apiKey))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 401) {
        throw const AlertApiException(
          'Unauthorized (401): Invalid API key. Update your API key in Settings.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AlertApiException('Server returned HTTP ${response.statusCode}.');
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) {
        throw const AlertApiException(
          'The alerts endpoint returned an unexpected response.',
        );
      }

      return decoded
          .map((item) {
            if (item is! Map<String, dynamic>) {
              throw const FormatException(
                'An alert entry is not a JSON object.',
              );
            }
            return WildlifeAlert.fromJson(item);
          })
          .toList(growable: false);
    } on AlertApiException {
      rethrow;
    } on FormatException catch (error) {
      throw AlertApiException('Could not read alerts: ${error.message}');
    } on http.ClientException catch (error) {
      throw AlertApiException(
        'Could not connect to the server: ${error.message}',
      );
    } on TimeoutException {
      throw const AlertApiException(
        'The server did not respond within 5 seconds.',
      );
    } on Exception catch (error) {
      throw AlertApiException('Failed to load alerts: $error');
    }
  }

  Future<Map<String, dynamic>> deleteAllAlerts() async {
    final root = ApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse('$root/api/alerts');
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const AlertApiException('Enter a valid HTTP or HTTPS server URL.');
    }

    try {
      final response = await _client
          .delete(uri, headers: ApiConfig.defaultHeaders)
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 401) {
        throw const AlertApiException(
          'Unauthorized (401): Invalid API key. Update your API key in Settings.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AlertApiException('Server returned HTTP ${response.statusCode}.');
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['deleted_records'] is! int ||
          decoded['deleted_files'] is! int) {
        throw const AlertApiException(
          'The delete endpoint returned an unexpected response.',
        );
      }
      return decoded;
    } on AlertApiException {
      rethrow;
    } on FormatException catch (error) {
      throw AlertApiException(
        'Could not read delete response: ${error.message}',
      );
    } on http.ClientException catch (error) {
      throw AlertApiException(
        'Could not connect to the server: ${error.message}',
      );
    } on TimeoutException {
      throw const AlertApiException(
        'The server did not respond within 5 seconds.',
      );
    } on Exception catch (error) {
      throw AlertApiException('Failed to delete alerts: $error');
    }
  }

  Future<List<CameraStatus>> fetchCameras() async {
    final root = ApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse('$root/api/cameras');
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const AlertApiException('Enter a valid HTTP or HTTPS server URL.');
    }

    try {
      final response = await _client
          .get(uri, headers: ApiConfig.defaultHeaders)
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 401) {
        throw const AlertApiException(
          'Unauthorized (401): Invalid API key. Update your API key in Settings.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AlertApiException('Server returned HTTP ${response.statusCode}.');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic> || decoded['cameras'] is! List) {
        throw const AlertApiException(
          'The cameras endpoint returned an unexpected response.',
        );
      }
      return (decoded['cameras'] as List)
          .whereType<Map>()
          .map(
            (item) => CameraStatus.fromJson(
              item.map((key, value) => MapEntry(key.toString(), value)),
            ),
          )
          .toList(growable: false);
    } on AlertApiException {
      rethrow;
    } on http.ClientException catch (error) {
      throw AlertApiException(
        'Could not connect to the server: ${error.message}',
      );
    } on TimeoutException {
      throw const AlertApiException(
        'The server did not respond within 5 seconds.',
      );
    } on Exception catch (error) {
      throw AlertApiException('Failed to load cameras: $error');
    }
  }

  Future<SnapshotResult> fetchCameraSnapshot(
    String cameraId, {
    http.Client? client,
  }) async {
    final root = ApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final encodedCameraId = Uri.encodeComponent(cameraId);
    final uri = Uri.tryParse('$root/api/stream/$encodedCameraId/snapshot');
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const AlertApiException('Enter a valid HTTP or HTTPS server URL.');
    }

    final requestClient = client ?? _client;
    try {
      final response = await requestClient
          .get(uri, headers: ApiConfig.imageHeaders)
          .timeout(const Duration(seconds: 4));
      if (response.statusCode == 401) {
        throw const AlertApiException(
          'Unauthorized (401): Invalid API key. Update your API key in Settings.',
        );
      }
      if (response.statusCode == 404) {
        return const SnapshotResult(isOffline: true);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AlertApiException('Server returned HTTP ${response.statusCode}.');
      }
      return SnapshotResult(
        isOffline: false,
        bytes: response.bodyBytes,
        frameSequence: response.headers['x-frame-seq'],
      );
    } on AlertApiException {
      rethrow;
    } on http.ClientException catch (error) {
      throw AlertApiException(
        'Could not connect to the server: ${error.message}',
      );
    } on TimeoutException {
      throw const AlertApiException('The camera snapshot timed out.');
    } on Exception catch (error) {
      throw AlertApiException('Failed to load camera snapshot: $error');
    }
  }

  Map<String, String> _headers(String? apiKey) {
    if (apiKey == null) return ApiConfig.defaultHeaders;
    return {...ApiConfig.defaultHeaders, 'X-API-Key': apiKey};
  }

  void close() {
    _client.close();
  }
}
