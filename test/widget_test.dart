import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wildlife_app/config/api_config.dart';
import 'package:wildlife_app/models/alert_model.dart';
import 'package:wildlife_app/services/alert_api_service.dart';
import 'package:wildlife_app/utils/time_formatter.dart';

void main() {
  test('resolves relative image paths against the configured base URL', () {
    final originalBaseUrl = ApiConfig.baseUrl;
    addTearDown(() => ApiConfig.baseUrl = originalBaseUrl);
    ApiConfig.baseUrl = 'http://10.0.2.2:8000/';

    expect(
      ApiConfig.resolveImageUrl('/uploads/camera.jpg'),
      'http://10.0.2.2:8000/uploads/camera.jpg',
    );
    expect(
      ApiConfig.resolveImageUrl('https://cdn.example/camera.jpg'),
      'https://cdn.example/camera.jpg',
    );
  });

  test('parses numeric fields and classifies alert severity', () {
    final alert = WildlifeAlert.fromJson({
      'id': 42.0,
      'timestamp': '2026-11-04T14:44:08.371666',
      'camera_id': 'EDGE_CAM_01_MADURAI',
      'lat': 9,
      'lon': 78.1,
      'base_category': 'Animal',
      'threat_label': 'Tiger',
      'confidence': 0.87,
      'image_path': '/uploads/tiger.jpg',
    });

    expect(alert.id, 42);
    expect(alert.lat, 9.0);
    expect(alert.lon, 78.1);
    expect(alert.confidencePercent, 87);
    expect(alert.severity, AlertSeverity.medium);
  });

  test('API headers use the current key and image headers omit Accept', () {
    final originalKey = ApiConfig.apiKey;
    addTearDown(() => ApiConfig.apiKey = originalKey);
    ApiConfig.apiKey = 'updated-test-key';

    expect(ApiConfig.defaultHeaders['X-API-Key'], 'updated-test-key');
    expect(ApiConfig.imageHeaders['X-API-Key'], 'updated-test-key');
    expect(ApiConfig.imageHeaders.containsKey('Accept'), isFalse);
  });

  test(
    'delete-all sends authenticated DELETE and returns deletion counts',
    () async {
      final originalUrl = ApiConfig.baseUrl;
      final originalKey = ApiConfig.apiKey;
      addTearDown(() {
        ApiConfig.baseUrl = originalUrl;
        ApiConfig.apiKey = originalKey;
      });
      ApiConfig.baseUrl = 'http://localhost:8000/';
      ApiConfig.apiKey = 'delete-test-key';

      final client = MockClient((request) async {
        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/alerts');
        expect(request.headers['x-api-key'], 'delete-test-key');
        expect(request.headers['accept'], 'application/json');
        return http.Response(
          jsonEncode({
            'status': 'cleared',
            'deleted_records': 13,
            'deleted_files': 13,
          }),
          200,
        );
      });
      final service = AlertApiService(client: client);
      addTearDown(service.close);

      final result = await service.deleteAllAlerts();
      expect(result['deleted_records'], 13);
      expect(result['deleted_files'], 13);
    },
  );

  test('401 errors clearly direct the user to API key settings', () async {
    final service = AlertApiService(
      client: MockClient((_) async => http.Response('', 401)),
    );
    addTearDown(service.close);

    await expectLater(
      service.fetchAlerts(),
      throwsA(
        predicate(
          (error) => error.toString() == 'Unauthorized (401): Invalid API key. Update your API key in Settings.',
        ),
      ),
    );
  });

  test('formats naive UTC and offset timestamps as IST', () {
    expect(
      formatAlertTimestampIst('2026-12-02T14:00:00'),
      '02 Dec 2026 • 07:30 PM IST',
    );
    expect(
      formatAlertTimestampIst('2026-12-02T10:00:00+02:00'),
      '02 Dec 2026 • 01:30 PM IST',
    );
  });
}
