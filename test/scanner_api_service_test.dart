import 'dart:async';
import 'dart:convert';

import 'package:cloudguard/models/iam_inventory_models.dart';
import 'package:cloudguard/models/scan_history_models.dart';
import 'package:cloudguard/services/cognito_auth_service.dart';
import 'package:cloudguard/services/cognito_registration_service.dart';
import 'package:cloudguard/services/scanner_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('ScannerApiService', () {
    test(
      'sends inventory action with Cognito Access Token and parses data',
      () async {
        final token = _jwt('access');
        final auth = _FakeAuthService(token);
        var requestCount = 0;
        final client = MockClient((request) async {
          requestCount++;
          expect(request.method, 'POST');
          expect(request.url.path, '/scanner');
          expect(request.headers['authorization'], 'Bearer $token');
          expect(jsonDecode(request.body), <String, Object?>{
            'action': 'inventory',
          });
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'source': 'AWS_IAM',
              'timestamp': '2026-12-15T09:00:00Z',
              'data': <String, Object?>{
                'summary': <String, int>{'total_users': 1, 'total_roles': 2},
                'users': <Object>[
                  <String, String>{
                    'id': 'AID001',
                    'name': 'aws-user',
                    'arn': 'arn:aws:iam::123456789012:user/aws-user',
                  },
                ],
                'roles': <Object>[],
                'groups': <Object>[],
                'policies': <Object>[],
              },
            }),
            200,
          );
        });
        final service = _service(auth, client);

        final inventory = await service.getInventory();

        expect(inventory, isA<IamInventory>());
        expect(inventory.summary.totalUsers, 1);
        expect(inventory.users.single.name, 'aws-user');
        expect(inventory.source, 'AWS_IAM');
        expect(inventory.timestamp, '2026-12-15T09:00:00Z');
        expect(requestCount, 1);
        service.dispose();
      },
    );

    test(
      'keeps PARTIAL score null and returns backend storage status',
      () async {
        final auth = _FakeAuthService(_jwt('access'));
        final client = MockClient(
          (_) async => http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'action': 'scan',
              'scan_id': 'scan-42',
              'timestamp': '2026-12-14T03:00:00Z',
              'analysis': <String, Object?>{
                'security_score': null,
                'total_findings': 0,
                'severity_counts': <String, int>{},
                'findings': <Object>[],
                'scan_status': 'PARTIAL',
                'errors': <String>['IAM API partial response'],
              },
              'storage': <String, Object?>{'saved': true, 'scan_key': 'key-42'},
              'data': <String, Object?>{
                'summary': <String, int>{'total_users': 0},
              },
            }),
            200,
          ),
        );
        final service = _service(auth, client);

        final scan = await service.startScan();

        expect(scan, isA<ScanRecord>());
        expect(scan.securityScore, isNull);
        expect(scan.scanStatus, 'PARTIAL');
        expect(scan.storageSaved, isTrue);
        expect(scan.errors, contains('IAM API partial response'));
        service.dispose();
      },
    );

    test('passes backend cursor unchanged and does not invent one', () async {
      final auth = _FakeAuthService(_jwt('access'));
      final client = MockClient((request) async {
        expect(jsonDecode(request.body), <String, Object?>{
          'action': 'history',
          'limit': 20,
          'cursor': 'cursor-from-backend',
        });
        return http.Response(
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
        );
      });
      final service = _service(auth, client);

      final page = await service.getHistory(cursor: 'cursor-from-backend');

      expect(page.items, isEmpty);
      expect(page.nextCursor, isNull);
      service.dispose();
    });

    test('detail action sends scan_key rather than scan_id', () async {
      final auth = _FakeAuthService(_jwt('access'));
      final client = MockClient((request) async {
        expect(jsonDecode(request.body), <String, Object?>{
          'action': 'detail',
          'scan_key': 'dynamodb-sort-key',
        });
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'scan_key': 'dynamodb-sort-key',
              'scan_id': 'scan-id',
              'scan_status': 'COMPLETED',
              'security_score': 67,
              'findings': <Object>[],
            },
          }),
          200,
        );
      });
      final service = _service(auth, client);

      final detail = await service.getScanDetail(scanKey: 'dynamodb-sort-key');

      expect(detail.scanKey, 'dynamodb-sort-key');
      expect(detail.scanId, 'scan-id');
      service.dispose();
    });

    test(
      'returns an empty latest result only when backend returns data null',
      () async {
        final auth = _FakeAuthService(_jwt('access'));
        final client = MockClient(
          (_) async => http.Response(
            '{"success":true,"action":"latest","data":null}',
            200,
          ),
        );
        final service = _service(auth, client);

        expect(await service.getLatestScan(), isNull);
        service.dispose();
      },
    );

    test('does not send ID Token to Scanner API', () async {
      final auth = _FakeAuthService(_jwt('id'));
      var requestCount = 0;
      final client = MockClient((_) async {
        requestCount++;
        return http.Response('{}', 200);
      });
      final service = _service(auth, client);

      await expectLater(
        service.getLatestScan,
        throwsA(
          isA<ScannerApiException>().having(
            (error) => error.code,
            'code',
            'InvalidTokenType',
          ),
        ),
      );

      expect(requestCount, 0);
      service.dispose();
    });

    test('maps 403 without retrying or inventing data', () async {
      final auth = _FakeAuthService(_jwt('access'));
      var requestCount = 0;
      final client = MockClient((_) async {
        requestCount++;
        return http.Response('{"message":"Forbidden"}', 403);
      });
      final service = _service(auth, client);

      await expectLater(
        service.getInventory,
        throwsA(
          isA<ScannerApiException>().having(
            (error) => error.statusCode,
            'statusCode',
            403,
          ),
        ),
      );

      expect(requestCount, 1);
      service.dispose();
    });

    test('maps 401 to a sign-in-required error', () async {
      final auth = _FakeAuthService(_jwt('access'));
      final client = MockClient((_) async => http.Response('{}', 401));
      final service = _service(auth, client);

      await expectLater(
        service.getLatestScan,
        throwsA(
          isA<ScannerApiException>().having(
            (error) => error.requiresSignIn,
            'requiresSignIn',
            isTrue,
          ),
        ),
      );
      service.dispose();
    });

    test('maps network failure and request timeout without retry', () async {
      final auth = _FakeAuthService(_jwt('access'));
      var networkRequestCount = 0;
      final networkClient = MockClient((_) async {
        networkRequestCount++;
        throw http.ClientException('offline');
      });
      final networkService = _service(auth, networkClient);

      await expectLater(
        networkService.getLatestScan,
        throwsA(
          isA<ScannerApiException>().having(
            (error) => error.code,
            'code',
            'NetworkError',
          ),
        ),
      );
      expect(networkRequestCount, 1);
      networkService.dispose();

      final timeoutClient = MockClient(
        (_) => Completer<http.Response>().future,
      );
      final timeoutService = _service(
        auth,
        timeoutClient,
        timeout: const Duration(milliseconds: 10),
      );
      await expectLater(
        timeoutService.getLatestScan,
        throwsA(
          isA<ScannerApiException>().having(
            (error) => error.code,
            'code',
            'Timeout',
          ),
        ),
      );
      timeoutService.dispose();
    });

    test('maps invalid JSON as backend response error', () async {
      final auth = _FakeAuthService(_jwt('access'));
      final client = MockClient(
        (_) async => http.Response('<html>error</html>', 200),
      );
      final service = _service(auth, client);

      await expectLater(
        service.getLatestScan,
        throwsA(
          isA<ScannerApiException>().having(
            (error) => error.code,
            'code',
            'InvalidResponse',
          ),
        ),
      );
      service.dispose();
    });
  });
}

ScannerApiService _service(
  CognitoAuthService auth,
  http.Client client, {
  Duration timeout = const Duration(seconds: 30),
}) => ScannerApiService(
  authService: auth,
  client: client,
  endpointUrl: 'https://unit.test/scanner',
  timeout: timeout,
);

String _jwt(String tokenUse) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode(<String, Object?>{'token_use': tokenUse})))
      .replaceAll('=', '');
  return 'header.$payload.signature';
}

class _FakeAuthService extends CognitoAuthService {
  final String? token;

  _FakeAuthService(this.token)
    : super(
        userPoolService: CognitoRegistrationService(
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
      );

  @override
  Future<String?> getValidAccessToken() async => token;
}
