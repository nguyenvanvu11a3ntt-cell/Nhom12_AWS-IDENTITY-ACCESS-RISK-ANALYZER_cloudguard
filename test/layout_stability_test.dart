import 'dart:async';
import 'dart:convert';

import 'package:cloudguard/models/cloudguard_role.dart';
import 'package:cloudguard/models/cloudguard_tab.dart';
import 'package:cloudguard/models/iam_inventory_models.dart';
import 'package:cloudguard/models/scan_history_models.dart'
    show ScanRecord, ScanHistoryPage;
import 'package:cloudguard/screens/alerts_page.dart';
import 'package:cloudguard/screens/analyzer_page.dart';
import 'package:cloudguard/screens/dashboard_page.dart';
import 'package:cloudguard/screens/scan_history_page.dart' as history_ui;
import 'package:cloudguard/screens/users_page.dart';
import 'package:cloudguard/services/cloudwatch_telemetry_service.dart';
import 'package:cloudguard/services/cognito_auth_service.dart';
import 'package:cloudguard/services/cognito_registration_service.dart';
import 'package:cloudguard/services/scanner_api_service.dart';
import 'package:cloudguard/state/cloudguard_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const _record = <String, Object?>{
  'scan_id': 'scan-123',
  'scan_key': 'SCAN#123',
  'timestamp': '2026-12-15T08:00:00Z',
  'source': 'AWS_IAM',
  'simulated': false,
  'security_score': 67,
  'score_type': 'CLOUDGUARD_HEURISTIC',
  'total_findings': 1,
  'scan_status': 'PARTIAL',
  'severity_counts': {'HIGH': 1},
  'inventory_summary': {
    'total_users': 2,
    'total_roles': 15,
    'total_groups': 1,
    'total_policies': 3,
  },
  'coverage': {
    'users_analyzed': 2,
    'standard_roles_analyzed': 2,
    'roles_skipped': 13,
    'groups_covered': false,
    'limitations': ['Chưa phân tích toàn bộ quyền hiệu lực'],
    'skipped_resources': ['AWSServiceRoleForExampleWithLongName'],
  },
  'findings': [
    {
      'rule_id': 'R04',
      'severity': 'HIGH',
      'resource_type': 'IAM_ROLE',
      'resource_name': 'ExampleRoleWithAnExtremelyLongNameForSmallScreens',
      'title': 'Vai trò có quyền quản trị cần được xem xét',
      'description': 'Mô tả phát hiện do Backend trả về.',
      'recommendation': 'Rà soát quyền được cấp.',
      'evidence': {'policy': 'AdministratorAccess'},
    },
  ],
};

const _inventory = <String, Object?>{
  'summary': {
    'total_users': 2,
    'total_roles': 15,
    'total_groups': 1,
    'total_policies': 3,
  },
  'users': [],
  'roles': [
    {
      'id': 'role-1',
      'name': 'ExampleRoleWithAnExtremelyLongNameForSmallScreens',
      'arn': 'arn:aws:iam::123456789012:role/ExampleRoleWithAnExtremelyLongNameForSmallScreens',
      'type': 'STANDARD',
    },
  ],
  'groups': [],
  'policies': [],
};

void main() {
  testWidgets(
    'closing detail and signing out while loading discards late data',
    (tester) async {
      final detail = Completer<ScanRecord>();
      final fixture = _Fixture(detail: detail);
      await tester.pumpWidget(_Harness(store: fixture.store, scale: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NavigationDestination).at(4));
      await tester.pumpAndSettle();
      final card = find.widgetWithText(
        ListTile,
        fixture.store.history.first.formattedTime,
      );
      await _reveal(tester, card);
      await tester.tap(card);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Chi tiết lần quét'), findsOneWidget);
      expect(fixture.store.isLoadingDetail, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await fixture.auth.signOut();
      await tester.pumpWidget(const SizedBox.shrink());
      fixture.dispose();
      detail.complete(ScanRecord.fromJson(_record));
      await tester.pump();
      expect(fixture.store.scanDetail, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in const [Size(320, 640), Size(360, 640), Size(393, 852)]) {
    for (final scale in const [1.0, 1.2, 1.5]) {
      testWidgets(
        'all tabs and details at ${size.width}x${size.height} scale $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final fixture = _Fixture();
          await _pumpAndCheck(
            tester,
            _Harness(store: fixture.store, scale: scale),
          );
          expect(tester.takeException(), isNull);
          for (var index = 1; index < 5; index++) {
            await tester.tap(find.byType(NavigationDestination).at(index));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'tab $index');
            if (index == 1) {
              final roleFilter = find.widgetWithText(ChoiceChip, 'Vai trò');
              await _revealInPage(tester, roleFilter, find.byType(UsersPage));
              await tester.tap(roleFilter);
              await tester.pumpAndSettle();
              final role = find.descendant(
                of: find.byType(UsersPage),
                matching: find.text(
                  'ExampleRoleWithAnExtremelyLongNameForSmallScreens',
                ),
              );
              await _revealInPage(tester, role, find.byType(UsersPage));
              await tester.tap(role);
              await tester.pumpAndSettle();
              expect(find.text('ARN'), findsOneWidget);
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: 'IAM detail');
            }
          }
          expect(find.text('Lịch sử Scanner Backend'), findsOneWidget);
          final historyCard = find.widgetWithText(
            ListTile,
            fixture.store.history.first.formattedTime,
          );
          await _reveal(tester, historyCard);
          await tester.tap(historyCard);
          await tester.pumpAndSettle();
          expect(find.text('Chi tiết lần quét'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'scan detail');
          final coverage = find.text('Phạm vi phân tích');
          await _reveal(tester, coverage);
          await tester.tap(coverage);
          await tester.pumpAndSettle();
          final limitations = find.text('Giới hạn bộ phân tích');
          await _reveal(tester, limitations);
          await tester.tap(limitations);
          await tester.pumpAndSettle();
          expect(
            find.text('Chưa phân tích toàn bộ quyền hiệu lực'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull, reason: 'coverage');
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'close detail');
          await tester.tap(find.byType(NavigationDestination).at(3));
          await tester.pumpAndSettle();
          final finding = find.descendant(
            of: find.byType(AlertsPage),
            matching: find.text(_recordFindingTitle),
          );
          if (finding.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              finding,
              250,
              scrollable: find.descendant(
                of: find.byType(AlertsPage),
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Scrollable &&
                      widget.axisDirection == AxisDirection.down,
                ),
              ),
            );
          }
          await _reveal(tester, finding);
          await tester.tap(finding);
          await tester.pumpAndSettle();
          expect(find.text('Khuyến nghị'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'finding detail');
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox.shrink());
          fixture.dispose();
        },
      );
    }
  }
}

const _recordFindingTitle = 'Vai trò có quyền quản trị cần được xem xét';

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(
    tester.element(finder),
    alignment: 0.2,
    alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
  );
  await tester.pumpAndSettle();
}

Future<void> _revealInPage(
  WidgetTester tester,
  Finder finder,
  Finder page,
) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.descendant(
        of: page,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      ),
    );
  }
  await _reveal(tester, finder);
}

class _Fixture {
  final auth = _TestAuth();
  late final ScannerApiService scanner;
  late final CloudWatchTelemetryService telemetry;
  late final CloudGuardStore store;

  _Fixture({Completer<ScanRecord>? detail}) {
    scanner = _FixtureScanner(auth, detail: detail);
    telemetry = CloudWatchTelemetryService(
      authService: auth,
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );
    store =
        CloudGuardStore(
            scannerApi: scanner,
            telemetryService: telemetry,
            role: CloudGuardRole.admin,
          )
          ..latestScan = ScanRecord.fromJson(_record)
          ..inventory = IamInventory.fromJson(_inventory)
          ..history.add(ScanRecord.fromJson(_record));
  }

  void dispose() {
    store.dispose();
    scanner.dispose();
    telemetry.dispose();
    auth.dispose();
  }
}

Future<void> _pumpAndCheck(WidgetTester tester, Widget widget) async {
  final errors = <FlutterErrorDetails>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    errors.add(details);
    previous?.call(details);
  };
  try {
    await tester.pumpWidget(widget);
    await tester.pumpAndSettle();
  } finally {
    FlutterError.onError = previous;
  }
  for (final error in errors) {
    // Chuyển tiếp cho test binding và in vị trí để chẩn đoán khi test lỗi.
    debugPrint(error.toString());
  }
}

class _FixtureScanner extends ScannerApiService {
  final Completer<ScanRecord>? detail;

  _FixtureScanner(CognitoAuthService auth, {this.detail})
    : super(
        authService: auth,
        client: MockClient((_) async => http.Response('{}', 200)),
      );

  @override
  Future<IamInventory> getInventory() async =>
      IamInventory.fromJson(_inventory);

  @override
  Future<ScanHistoryPage> getHistory({int limit = 20, String? cursor}) async =>
      ScanHistoryPage(
        count: 1,
        items: [ScanRecord.fromJson(_record)],
        hasMore: false,
        nextCursor: null,
      );

  @override
  Future<ScanRecord> getScanDetail({required String scanKey}) async {
    if (detail != null) return detail!.future;
    return ScanRecord.fromJson(_record);
  }
}

class _TestAuth extends CognitoAuthService {
  _TestAuth()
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

class _Harness extends StatefulWidget {
  final CloudGuardStore store;
  final double scale;

  const _Harness({required this.store, required this.scale});

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  int index = 0;

  void select(CloudGuardTab tab) {
    setState(() => index = CloudGuardTab.values.indexOf(tab));
    if (tab == CloudGuardTab.inventory) widget.store.loadInventory();
    if (tab == CloudGuardTab.history) widget.store.loadHistory();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(widget.scale)),
      child: child!,
    ),
    home: Scaffold(
      body: IndexedStack(
        index: index,
        children: [
          DashboardPage(
            store: widget.store,
            onNavigateTab: select,
            onSignOut: () {},
          ),
          UsersPage(store: widget.store),
          AnalyzerPage(store: widget.store, onNavigateTab: select),
          AlertsPage(store: widget.store),
          history_ui.ScanHistoryPage(store: widget.store),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => select(CloudGuardTab.values[value]),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard),
            label: 'Tổng quan',
          ),
          NavigationDestination(icon: Icon(Icons.people), label: 'IAM'),
          NavigationDestination(icon: Icon(Icons.policy), label: 'Phân tích'),
          NavigationDestination(icon: Icon(Icons.warning), label: 'Phát hiện'),
          NavigationDestination(icon: Icon(Icons.history), label: 'Lịch sử'),
        ],
      ),
    ),
  );
}
