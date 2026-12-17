import 'dart:convert';

import 'package:cloudguard/models/cloudguard_role.dart';
import 'package:cloudguard/models/iam_inventory_models.dart';
import 'package:cloudguard/models/scan_history_models.dart';
import 'package:cloudguard/services/cognito_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CloudGuard RBAC', () {
    test('reads groups from the Cognito Access Token claims', () {
      final payload = base64Url
          .encode(
            utf8.encode(
              jsonEncode(<String, Object?>{
                'token_use': 'access',
                'cognito:groups': <String>['CloudGuard-Auditors'],
              }),
            ),
          )
          .replaceAll('=', '');
      final session = CognitoSession(accessToken: 'header.$payload.signature');

      expect(session.accessTokenUse, 'access');
      expect(session.accessTokenGroups, <String>['CloudGuard-Auditors']);
      expect(
        cloudGuardRoleFromGroups(session.accessTokenGroups),
        CloudGuardRole.auditor,
      );
    });

    test('Admin takes precedence when token includes both groups', () {
      expect(
        cloudGuardRoleFromGroups(const [
          'CloudGuard-Auditors',
          'CloudGuard-Admins',
        ]),
        CloudGuardRole.admin,
      );
    });

    test('Auditor is read-only and unknown group has no Scanner access', () {
      final auditor = cloudGuardRoleFromGroups(const ['CloudGuard-Auditors']);
      final noRole = cloudGuardRoleFromGroups(const ['OtherGroup']);

      expect(auditor.canViewResults, isTrue);
      expect(auditor.canInventory, isFalse);
      expect(auditor.canScan, isFalse);
      expect(noRole, CloudGuardRole.none);
      expect(noRole.canViewResults, isFalse);
    });
  });

  group('Scanner response models', () {
    test('preserves null security score for a PARTIAL response', () {
      final record = ScanRecord.fromScanResponse(<String, Object?>{
        'success': true,
        'scan_id': 'scan-123',
        'timestamp': '2026-12-14T01:02:03Z',
        'analysis': <String, Object?>{
          'security_score': null,
          'score_type': 'CLOUDGUARD_RISK',
          'total_findings': 1,
          'severity_counts': <String, int>{'HIGH': 1},
          'findings': <Object>[
            <String, Object?>{
              'rule_id': 'R01',
              'severity': 'HIGH',
              'severity_label': 'Cao',
              'resource_type': 'IAM_USER',
              'resource_name': 'user-a',
              'title': 'MFA chưa bật',
              'description': 'Finding do backend trả về.',
              'recommendation': 'Bật MFA.',
              'evidence': <String, Object?>{'mfa_enabled': false},
            },
          ],
          'scan_status': 'PARTIAL',
          'errors': <String>['Một số API IAM không phản hồi'],
        },
        'storage': <String, Object?>{'saved': true, 'scan_key': 'SCAN#123'},
        'data': <String, Object?>{
          'summary': <String, int>{'total_users': 3, 'total_roles': 4},
        },
      });

      expect(record.securityScore, isNull);
      expect(record.scanStatus, 'PARTIAL');
      expect(record.scanKey, 'SCAN#123');
      expect(record.storageSaved, isTrue);
      expect(record.inventorySummary['total_users'], 3);
      expect(record.findings.single.ruleId, 'R01');
      expect(record.errors, hasLength(1));
    });

    test('parses actual IAM resource values and AWS role types', () {
      final inventory = IamInventory.fromJson(<String, Object?>{
        'summary': <String, int>{
          'total_users': 2,
          'total_roles': 5,
          'total_groups': 1,
          'total_policies': 3,
          'service_linked_roles': 2,
          'aws_system_roles': 1,
          'standard_roles': 2,
        },
        'users': <Object>[
          <String, String>{
            'id': 'AID123',
            'name': 'real-user',
            'arn': 'arn:aws:iam::123456789012:user/real-user',
            'created_at': '2026-01-01T00:00:00Z',
          },
        ],
        'roles': <Object>[
          <String, String>{
            'id': 'role-1',
            'name': 'AWSServiceRoleForTest',
            'arn': 'arn:aws:iam::123456789012:role/aws-service-role/test',
            'type': 'SERVICE_LINKED',
          },
        ],
        'groups': <Object>[],
        'policies': <Object>[],
      });

      expect(inventory.summary.totalUsers, 2);
      expect(inventory.users.single.name, 'real-user');
      expect(inventory.roles.single.roleType, 'SERVICE_LINKED');
      expect(inventory.groups, isEmpty);
    });

    test('uses only the backend cursor for pagination', () {
      final page = ScanHistoryPage.fromJson(<String, Object?>{
        'success': true,
        'data': <String, Object?>{
          'count': 1,
          'items': <Object>[
            <String, Object?>{
              'scan_key': '2026-12-14T00:00:00Z#scan-1',
              'scan_id': 'scan-1',
              'timestamp': '2026-12-14T00:00:00Z',
              'security_score': 67,
              'total_findings': 2,
              'scan_status': 'COMPLETED',
            },
          ],
          'has_more': true,
          'next_cursor': 'backend-cursor-value',
        },
      });

      expect(page.count, 1);
      expect(page.items.single.scanKey, '2026-12-14T00:00:00Z#scan-1');
      expect(page.hasMore, isTrue);
      expect(page.nextCursor, 'backend-cursor-value');
    });
  });
}
