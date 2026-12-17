import 'package:flutter_test/flutter_test.dart';
import 'package:cloudguard/main.dart';

void main() {
  test('app_started telemetry is limited to Admin and Auditor groups', () {
    expect(
      shouldSendAppStartedTelemetryForGroups(const ['CloudGuard-Admins']),
      isTrue,
    );
    expect(
      shouldSendAppStartedTelemetryForGroups(const ['CloudGuard-Auditors']),
      isTrue,
    );
    expect(
      shouldSendAppStartedTelemetryForGroups(const ['Some-Other-Group']),
      isFalse,
    );
    expect(shouldSendAppStartedTelemetryForGroups(const []), isFalse);
  });

  testWidgets('unauthenticated users see the Cognito sign-in gate', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const CloudGuardApp());

    expect(find.text('CloudGuard'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Tên đăng nhập hoặc email'), findsOneWidget);
    expect(find.text('Dashboard'), findsNothing);
  });
}
