import 'dart:convert';

import 'package:cloudguard/models/cloudguard_role.dart';
import 'package:cloudguard/screens/scan_history_page.dart';
import 'package:cloudguard/services/cloudwatch_telemetry_service.dart';
import 'package:cloudguard/services/cognito_auth_service.dart';
import 'package:cloudguard/services/cognito_registration_service.dart';
import 'package:cloudguard/services/scanner_api_service.dart';
import 'package:cloudguard/state/cloudguard_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('empty Backend history shows the empty state', (tester) async {
    final fixture = _Fixture(
      (_) async => http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'count': 0,
            'items': <Object>[],
            'has_more': false,
            'next_cursor': null,
          },
        }),
        200,
      ),
    );

    await fixture.store.loadHistory();
    expect(fixture.store.historyError, isNull);
    expect(fixture.store.history, isEmpty);
    await tester.pumpWidget(
      MaterialApp(home: ScanHistoryPage(store: fixture.store)),
    );
    expect(find.text('Backend chưa có lịch sử quét được lưu.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.dispose();
  });

  testWidgets('history request failure shows error without empty-state claim', (
    tester,
  ) async {
    final fixture = _Fixture(
      (_) async => throw http.ClientException('offline'),
    );

    await fixture.store.loadHistory();
    expect(fixture.store.historyError, isNotNull);
    expect(fixture.store.history, isEmpty);
    await tester.pumpWidget(
      MaterialApp(home: ScanHistoryPage(store: fixture.store)),
    );
    expect(find.text('Backend chưa có lịch sử quét được lưu.'), findsNothing);
    expect(
      find.text('Không kết nối được Scanner API. Hãy kiểm tra Internet.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.dispose();
  });
}

class _Fixture {
  final _Auth auth = _Auth();
  late final ScannerApiService scanner;
  late final CloudWatchTelemetryService telemetry;
  late final CloudGuardStore store;

  _Fixture(Future<http.Response> Function(http.Request) handler) {
    scanner = ScannerApiService(
      authService: auth,
      client: MockClient(handler),
      endpointUrl: 'https://unit.test/scanner',
    );
    telemetry = CloudWatchTelemetryService(
      authService: auth,
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );
    store = CloudGuardStore(
      scannerApi: scanner,
      telemetryService: telemetry,
      role: CloudGuardRole.auditor,
    );
  }

  void dispose() {
    store.dispose();
    scanner.dispose();
    telemetry.dispose();
    auth.dispose();
  }
}

class _Auth extends CognitoAuthService {
  _Auth()
    : super(
        userPoolService: CognitoRegistrationService(
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
      );

  @override
  Future<String?> getValidAccessToken() async {
    final payload = base64Url
        .encode(utf8.encode('{"token_use":"access"}'))
        .replaceAll('=', '');
    return 'header.$payload.signature';
  }
}
