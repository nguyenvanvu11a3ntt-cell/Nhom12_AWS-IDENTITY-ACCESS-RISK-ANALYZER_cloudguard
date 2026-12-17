import 'dart:async';
import 'dart:convert';

import 'package:cloudguard/models/cloudguard_role.dart';
import 'package:cloudguard/models/iam_inventory_models.dart';
import 'package:cloudguard/models/scan_history_models.dart';
import 'package:cloudguard/screens/users_page.dart';
import 'package:cloudguard/services/cloudwatch_telemetry_service.dart';
import 'package:cloudguard/services/cognito_auth_service.dart';
import 'package:cloudguard/services/cognito_registration_service.dart';
import 'package:cloudguard/services/scanner_api_service.dart';
import 'package:cloudguard/state/cloudguard_store.dart';
import 'package:cloudguard/widgets/coverage_section.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('long IAM names remain available on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final auth = _SessionAuth();
    final scanner = _scanner(auth, (_) async => http.Response('{}', 200));
    final telemetry = CloudWatchTelemetryService(authService: auth);
    final store = CloudGuardStore(
      scannerApi: scanner,
      telemetryService: telemetry,
      role: CloudGuardRole.admin,
    );
    const name = 'ExampleRoleWithAVeryLongNameForSmallAndroidScreens1234567890';
    store.inventory = IamInventory.fromJson({
      'summary': {'total_users': 1},
      'users': [
        {'name': name, 'arn': 'arn:example:very-long-resource-name'},
      ],
    });
    await tester.pumpWidget(MaterialApp(home: UsersPage(store: store)));
    await tester.ensureVisible(find.text(name));
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    expect(find.text(name), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    store.dispose();
    scanner.dispose();
    telemetry.dispose();
  });

  test('history does not invent a storage confirmation', () {
    final history = ScanRecord.fromJson(<String, Object?>{
      'scan_id': 'id',
      'scan_key': 'key',
      'scan_status': 'PARTIAL',
      'security_score': null,
    });
    final scan = ScanRecord.fromScanResponse(<String, Object?>{
      'scan_id': 'id',
      'storage': <String, Object?>{'scan_key': 'key'},
      'analysis': <String, Object?>{
        'scan_status': 'PARTIAL',
        'security_score': null,
      },
    });
    expect(history.origin, ScanRecordOrigin.history);
    expect(history.storageSaved, isNull);
    expect(scan.origin, ScanRecordOrigin.scanResponse);
    expect(scan.storageSaved, isNull);
    expect(scan.scanId, 'id');
    expect(scan.scanKey, 'key');
    expect(scan.scanStatus, 'PARTIAL');
    expect(scan.securityScore, isNull);
  });

  testWidgets(
    'coverage displays provided counts and expands skipped resources',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CoverageSection(
                coverage: <String, Object?>{
                  'users_analyzed': 3,
                  'standard_roles_analyzed': 2,
                  'managed_policies_checked': 4,
                  'roles_skipped': 1,
                  'groups_covered': false,
                  'limitations': <String>['Chưa phân tích quyền hiệu lực'],
                  'skipped_resources': <String>['role-example'],
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('Số IAM Users đã phân tích'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Phạm vi phân tích Groups'), findsOneWidget);
      await tester.ensureVisible(find.text('Tài nguyên được bỏ qua'));
      await tester.tap(find.text('Tài nguyên được bỏ qua'));
      await tester.pumpAndSettle();
      expect(find.text('role-example'), findsOneWidget);
    },
  );

  test('telemetry marks client errors and failures as errors', () async {
    final bodies = <Map<String, dynamic>>[];
    final auth = _SessionAuth();
    final service = CloudWatchTelemetryService(
      authService: auth,
      httpClient: MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('{}', 200);
      }),
    );
    await service.trackEvent(
      CloudGuardTelemetryEvent.clientError,
      metadata: {'errorType': 'StateError', 'password': 'hidden'},
    );
    await service.trackEvent(CloudGuardTelemetryEvent.scanFailed);
    await service.trackEvent(CloudGuardTelemetryEvent.scanCompleted);
    expect(bodies.map((b) => b['status']), ['error', 'error', 'success']);
    expect(bodies.first['metadata'], {'errorType': 'StateError'});
    service.dispose();
  });

  test(
    'slow telemetry does not delay scan and preserves event order',
    () async {
      final first = Completer<http.Response>();
      final events = <String>[];
      final auth = _SessionAuth();
      final telemetry = CloudWatchTelemetryService(
        authService: auth,
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          events.add(body['eventName'] as String);
          if (events.length == 1) return first.future;
          return http.Response('{}', 200);
        }),
      );
      final scanner = _scanner(auth, (_) async => _scanResponse());
      final store = CloudGuardStore(
        scannerApi: scanner,
        telemetryService: telemetry,
        role: CloudGuardRole.admin,
      );
      final result = await store.runScan().timeout(const Duration(seconds: 1));
      expect(result?.storageSaved, isTrue);
      first.complete(http.Response('{}', 200));
      await telemetry.flush();
      expect(events, ['scan_started', 'scan_completed']);
      store.dispose();
      scanner.dispose();
      telemetry.dispose();
    },
  );

  test('telemetry timeout is swallowed and later events can proceed', () async {
    var calls = 0;
    final telemetry = CloudWatchTelemetryService(
      authService: _SessionAuth(),
      timeout: const Duration(milliseconds: 15),
      httpClient: MockClient((_) async {
        calls++;
        if (calls == 1) return Completer<http.Response>().future;
        return http.Response('{}', 200);
      }),
    );
    unawaited(telemetry.trackEvent(CloudGuardTelemetryEvent.scanStarted));
    await telemetry.trackEvent(CloudGuardTelemetryEvent.scanFailed);
    expect(calls, 2);
    telemetry.dispose();
  });

  test('switching session discards old scan and queued telemetry', () async {
    final auth = _SessionAuth();
    final started = Completer<void>();
    final response = Completer<http.Response>();
    final events = <String>[];
    final telemetry = CloudWatchTelemetryService(
      authService: auth,
      httpClient: MockClient((request) async {
        events.add((jsonDecode(request.body) as Map)['eventName'] as String);
        return http.Response('{}', 200);
      }),
    );
    final scanner = _scanner(auth, (_) async {
      started.complete();
      return response.future;
    });
    final store = CloudGuardStore(
      scannerApi: scanner,
      telemetryService: telemetry,
      role: CloudGuardRole.admin,
    );
    final pending = store.runScan();
    await started.future;
    auth.generation++;
    response.complete(_scanResponse());
    expect(await pending, isNull);
    expect(store.latestScan, isNull);
    await telemetry.flush();
    expect(events, isNot(contains('scan_completed')));
    store.dispose();
    scanner.dispose();
    telemetry.dispose();
  });

  test(
    'duplicate scan requests are rejected and ordinary users cannot read',
    () async {
      final auth = _SessionAuth();
      final started = Completer<void>();
      final response = Completer<http.Response>();
      var calls = 0;
      final scanner = _scanner(auth, (_) async {
        calls++;
        started.complete();
        return response.future;
      });
      final telemetry = CloudWatchTelemetryService(
        authService: auth,
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      final admin = CloudGuardStore(
        scannerApi: scanner,
        telemetryService: telemetry,
        role: CloudGuardRole.admin,
      );
      final first = admin.runScan();
      await started.future;
      expect(await admin.runScan(), isNull);
      response.complete(_scanResponse());
      await first;
      final user = CloudGuardStore(
        scannerApi: scanner,
        telemetryService: telemetry,
        role: CloudGuardRole.none,
      );
      await user.loadLatest();
      await user.loadInventory();
      await user.loadHistory();
      expect(await user.runScan(), isNull);
      expect(calls, 1);
      await telemetry.flush();
      admin.dispose();
      user.dispose();
      scanner.dispose();
      telemetry.dispose();
    },
  );

  test('newer detail request cannot be overwritten by an older one', () async {
    final auth = _SessionAuth();
    final firstStarted = Completer<void>();
    final firstResponse = Completer<http.Response>();
    final scanner = _scanner(auth, (request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['scan_key'] == 'first') {
        firstStarted.complete();
        return firstResponse.future;
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'data': {'scan_key': 'second'},
        }),
        200,
      );
    });
    final telemetry = CloudWatchTelemetryService(authService: auth);
    final store = CloudGuardStore(
      scannerApi: scanner,
      telemetryService: telemetry,
      role: CloudGuardRole.auditor,
    );
    final first = store.loadDetail(const ScanRecord(scanKey: 'first'));
    await firstStarted.future;
    await store.loadDetail(const ScanRecord(scanKey: 'second'));
    firstResponse.complete(
      http.Response(
        jsonEncode({
          'success': true,
          'data': {'scan_key': 'first'},
        }),
        200,
      ),
    );
    expect(await first, isNull);
    expect(store.scanDetail?.scanKey, 'second');
    store.dispose();
    scanner.dispose();
    telemetry.dispose();
  });

  for (final status in [400, 401, 403, 500, 502, 503, 504]) {
    test('scanner preserves HTTP $status without retry', () async {
      var calls = 0;
      final scanner = _scanner(_SessionAuth(), (_) async {
        calls++;
        return http.Response('{"message":"error"}', status);
      });
      await expectLater(
        scanner.getLatestScan(),
        throwsA(
          isA<ScannerApiException>().having(
            (e) => e.statusCode,
            'statusCode',
            status,
          ),
        ),
      );
      expect(calls, 1);
      scanner.dispose();
    });
  }

  test('late refresh cannot overwrite a new Cognito session', () async {
    final refreshStarted = Completer<void>();
    final refreshResponse = Completer<http.Response>();
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['AuthFlow'] == 'REFRESH_TOKEN_AUTH') {
        refreshStarted.complete();
        return refreshResponse.future;
      }
      final username = (body['AuthParameters'] as Map)['USERNAME'];
      return _authResponse(username.toString(), username == 'old' ? 0 : 3600);
    });
    final auth = CognitoAuthService(
      userPoolService: CognitoRegistrationService(client: client),
    );
    await auth.signIn(username: 'old', password: 'test');
    final pending = auth.getValidAccessToken();
    await refreshStarted.future;
    await auth.signOut();
    await auth.signIn(username: 'new', password: 'test');
    refreshResponse.complete(_authResponse('old-refreshed', 3600));
    expect(await pending, isNull);
    expect(auth.currentSession.accessToken, _jwt('new'));
    auth.dispose();
  });
}

String _jwt(String subject) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'token_use': 'access', 'sub': subject})))
      .replaceAll('=', '');
  return 'header.$payload.signature';
}

http.Response _authResponse(String subject, int expires) => http.Response(
  jsonEncode({
    'AuthenticationResult': {
      'AccessToken': _jwt(subject),
      'RefreshToken': 'test-refresh',
      'ExpiresIn': expires,
    },
  }),
  200,
);

http.Response _scanResponse() => http.Response(
  jsonEncode({
    'success': true,
    'scan_id': 'id',
    'analysis': {'scan_status': 'PARTIAL', 'security_score': null},
    'storage': {'saved': true, 'scan_key': 'key'},
  }),
  200,
);

ScannerApiService _scanner(
  _SessionAuth auth,
  Future<http.Response> Function(http.Request) handler,
) => ScannerApiService(
  authService: auth,
  client: MockClient(handler),
  endpointUrl: 'https://unit.test/scanner',
);

class _SessionAuth extends CognitoAuthService {
  int generation = 0;

  @override
  int get sessionGeneration => generation;

  @override
  Future<String?> getValidAccessToken() async => _jwt('test');
}
