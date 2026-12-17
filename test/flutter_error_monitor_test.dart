import 'dart:convert';

import 'package:cloudguard/services/cloudwatch_telemetry_service.dart';
import 'package:cloudguard/services/cognito_auth_service.dart';
import 'package:cloudguard/services/cognito_registration_service.dart';
import 'package:cloudguard/services/flutter_error_monitor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('deduplicates only the same error for 60 seconds', () {
    var now = DateTime.utc(2026, 1, 1);
    final limiter = ClientErrorDeduplicator(clock: () => now, capacity: 2);
    expect(limiter.shouldReport(1, 0), isTrue);
    expect(limiter.shouldReport(1, 0), isFalse);
    expect(limiter.shouldReport(2, 0), isTrue);
    now = now.add(const Duration(seconds: 59));
    expect(limiter.shouldReport(1, 0), isFalse);
    now = now.add(const Duration(seconds: 1));
    expect(limiter.shouldReport(1, 0), isTrue);
    expect(limiter.shouldReport(1, 1), isTrue);
    expect(limiter.shouldReport(2, 1), isTrue);
    expect(limiter.shouldReport(3, 1), isTrue);
    expect(limiter.shouldReport(1, 1), isTrue);
    limiter.clear();
    expect(limiter.shouldReport(1, 1), isTrue);
  });

  test(
    'reports distinct fingerprints without sending exception details',
    () async {
      final bodies = <Map<String, dynamic>>[];
      final auth = _Auth();
      final telemetry = CloudWatchTelemetryService(
        authService: auth,
        httpClient: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('{}', 200);
        }),
      );
      final monitor = FlutterErrorMonitor(telemetry);
      FlutterErrorDetails error(String message) => FlutterErrorDetails(
        exception: FlutterError(message),
        stack: StackTrace.fromString(
          '#0 example (package:cloudguard/screens/dashboard_page.dart:32:1)',
        ),
        library: 'rendering library',
      );
      monitor.handle(error('First layout error'), telemetryAuthorized: true);
      monitor.handle(error('First layout error'), telemetryAuthorized: true);
      monitor.handle(error('Second layout error'), telemetryAuthorized: true);
      await telemetry.flush();
      expect(bodies, hasLength(2));
      expect(
        bodies.every(
          (b) => b['eventName'] == 'client_error' && b['status'] == 'error',
        ),
        isTrue,
      );
      expect(bodies.first['metadata'], {'errorType': 'FlutterError'});
      expect(jsonEncode(bodies), isNot(contains('layout error')));
      expect(jsonEncode(bodies), isNot(contains('dashboard_page')));
      auth.generation++;
      monitor.handle(error('First layout error'), telemetryAuthorized: true);
      await telemetry.flush();
      expect(bodies, hasLength(3));
      telemetry.dispose();
      auth.dispose();
    },
  );

  test('does not send client_error for an authenticated account without Scanner access', () async {
    final bodies = <Map<String, dynamic>>[];
    final auth = _Auth();
    final telemetry = CloudWatchTelemetryService(
      authService: auth,
      httpClient: MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('{}', 200);
      }),
    );
    final monitor = FlutterErrorMonitor(telemetry);
    monitor.handle(
      FlutterErrorDetails(exception: FlutterError('No Scanner access')),
      telemetryAuthorized: false,
    );
    await telemetry.flush();
    expect(bodies, isEmpty);
    telemetry.dispose();
    auth.dispose();
  });

  test('redacts common credentials and personal data in diagnostics', () {
    final text = redactDiagnosticText(
      'password=secret-value email=user@example.com Bearer abc.def.ghi AKIA1234567890ABCDEF',
    );
    expect(text, isNot(contains('secret-value')));
    expect(text, isNot(contains('user@example.com')));
    expect(text, isNot(contains('abc.def.ghi')));
    expect(text, isNot(contains('AKIA1234567890ABCDEF')));
    final json = redactDiagnosticText(
      '{"password":"private value","access_token":"opaque-token"}',
    );
    expect(json, isNot(contains('private value')));
    expect(json, isNot(contains('opaque-token')));
  });
}

class _Auth extends CognitoAuthService {
  int generation = 0;
  _Auth()
    : super(
        userPoolService: CognitoRegistrationService(
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
      );

  @override
  int get sessionGeneration => generation;

  @override
  Future<String?> getValidAccessToken() async => 'test-access-token';
}
