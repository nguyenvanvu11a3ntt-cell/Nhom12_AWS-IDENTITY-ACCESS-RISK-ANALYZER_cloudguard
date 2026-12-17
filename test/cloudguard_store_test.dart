import 'dart:convert';

import 'package:cloudguard/models/cloudguard_role.dart';
import 'package:cloudguard/services/cloudwatch_telemetry_service.dart';
import 'package:cloudguard/services/cognito_auth_service.dart';
import 'package:cloudguard/services/cognito_registration_service.dart';
import 'package:cloudguard/services/scanner_api_service.dart';
import 'package:cloudguard/state/cloudguard_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'scanner error emits failed telemetry and never completed telemetry',
    () async {
      final auth = _FakeAuthService(_accessToken());
      final telemetryEvents = <String>[];
      final telemetryClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        telemetryEvents.add(body['eventName'] as String);
        return http.Response('{"accepted":true}', 200);
      });
      final scannerClient = MockClient(
        (_) async => http.Response('{"message":"Backend error"}', 500),
      );
      final telemetry = CloudWatchTelemetryService(
        authService: auth,
        httpClient: telemetryClient,
      );
      final scanner = ScannerApiService(
        authService: auth,
        client: scannerClient,
        endpointUrl: 'https://unit.test/scanner',
      );
      final store = CloudGuardStore(
        scannerApi: scanner,
        telemetryService: telemetry,
        role: CloudGuardRole.admin,
      );

      final result = await store.runScan();
      await telemetry.flush();

      expect(result, isNull);
      expect(store.latestScan, isNull);
      expect(store.scanError, isNotNull);
      expect(telemetryEvents, <String>['scan_started', 'scan_failed']);
      expect(telemetryEvents, isNot(contains('scan_completed')));

      store.dispose();
      scanner.dispose();
      telemetry.dispose();
    },
  );

  test('Auditor cannot call scan action from the app state', () async {
    final auth = _FakeAuthService(_accessToken());
    var scannerRequestCount = 0;
    final scannerClient = MockClient((_) async {
      scannerRequestCount++;
      return http.Response('{}', 200);
    });
    final telemetryClient = MockClient((_) async => http.Response('{}', 200));
    final telemetry = CloudWatchTelemetryService(
      authService: auth,
      httpClient: telemetryClient,
    );
    final scanner = ScannerApiService(
      authService: auth,
      client: scannerClient,
      endpointUrl: 'https://unit.test/scanner',
    );
    final store = CloudGuardStore(
      scannerApi: scanner,
      telemetryService: telemetry,
      role: CloudGuardRole.auditor,
    );

    final result = await store.runScan();

    expect(result, isNull);
    expect(scannerRequestCount, 0);
    expect(store.latestScan, isNull);

    store.dispose();
    scanner.dispose();
    telemetry.dispose();
  });

  test(
    'does not report scan complete when Backend says history was not saved',
    () async {
      final auth = _FakeAuthService(_accessToken());
      final telemetryEvents = <String>[];
      final telemetryClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        telemetryEvents.add(body['eventName'] as String);
        return http.Response('{"accepted":true}', 200);
      });
      final scannerClient = MockClient(
        (_) async => http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'action': 'scan',
            'scan_id': 'scan-storage-failure',
            'timestamp': '2026-12-14T03:00:00Z',
            'analysis': <String, Object?>{
              'security_score': 67,
              'total_findings': 0,
              'severity_counts': <String, int>{},
              'findings': <Object>[],
              'scan_status': 'COMPLETED',
            },
            'storage': <String, Object?>{'saved': false},
            'data': <String, Object?>{
              'summary': <String, int>{'total_users': 0},
            },
          }),
          200,
        ),
      );
      final telemetry = CloudWatchTelemetryService(
        authService: auth,
        httpClient: telemetryClient,
      );
      final scanner = ScannerApiService(
        authService: auth,
        client: scannerClient,
        endpointUrl: 'https://unit.test/scanner',
      );
      final store = CloudGuardStore(
        scannerApi: scanner,
        telemetryService: telemetry,
        role: CloudGuardRole.admin,
      );

      final result = await store.runScan();
      await telemetry.flush();

      expect(result?.securityScore, 67);
      expect(result?.storageSaved, isFalse);
      expect(store.scanError, contains('chưa lưu lịch sử'));
      expect(telemetryEvents, <String>['scan_started', 'scan_failed']);
      expect(telemetryEvents, isNot(contains('scan_completed')));

      store.dispose();
      scanner.dispose();
      telemetry.dispose();
    },
  );
}

String _accessToken() {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode(<String, Object?>{'token_use': 'access'})))
      .replaceAll('=', '');
  return 'header.$payload.signature';
}

class _FakeAuthService extends CognitoAuthService {
  final String token;

  _FakeAuthService(this.token)
    : super(
        userPoolService: CognitoRegistrationService(
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
      );

  @override
  Future<String?> getValidAccessToken() async => token;
}
