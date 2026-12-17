# 02. Công nghệ Flutter và Android

## Phiên bản SDK và ứng dụng

| Thành phần | Bằng chứng hiện tại |
|---|---|
| Flutter | 3.50.1 Stable được báo bởi Flutter SDK trong workspace khi lập tài liệu |
| Dart | 3.14.0 theo Flutter SDK; pubspec yêu cầu SDK Dart ^3.14.0 |
| Flutter tối thiểu trong lock | >= 3.47.0 |
| Phiên bản ứng dụng | 1.0.0+1 trong pubspec.yaml |
| Android applicationId / namespace | com.example.cloudguard |
| Android language/build | MainActivity viết bằng Kotlin; Gradle dùng Kotlin DSL; target Java và Kotlin JVM 17 |
| Android Gradle Plugin | 9.3.1 trong android/settings.gradle.kts |
| Kotlin Gradle plugin | 2.4.20 trong android/settings.gradle.kts |
| Gradle Wrapper | 9.5.0 |
| Android SDK levels | Lấy từ Flutter Gradle plugin; không cố định số compileSdk/minSdk tại app/build.gradle.kts |
| Quyền mạng Android | android.permission.INTERNET |

Căn cứ: [pubspec.yaml, dòng 19](../../pubspec.yaml#L19), [android/settings.gradle.kts, dòng 20](../../android/settings.gradle.kts#L20), [android/app/build.gradle.kts, dòng 7](../../android/app/build.gradle.kts#L7), [MainActivity.kt](../../android/app/src/main/kotlin/com/example/cloudguard/MainActivity.kt), [AndroidManifest.xml, dòng 2](../../android/app/src/main/AndroidManifest.xml#L2), [gradle-wrapper.properties, dòng 5](../../android/gradle/wrapper/gradle-wrapper.properties#L5).

## Dependencies khai báo trực tiếp

Phiên bản ở cột “resolved” được đọc từ pubspec.lock; constraints ở pubspec.yaml là giới hạn tương thích, không phải phiên bản chính xác đã resolve.

| Package | Constraint | Resolved | Vai trò và nơi sử dụng |
|---|---:|---:|---|
| material_ui | ^1.1.0 | 1.12.0 | Widget Material, layout, navigation, input và theme. Được import rộng trong main, screens, widgets và theme. Đây là Flutter UI library, không phải AWS service. |
| http | ^1.6.0 | 1.6.0 | HTTP client cho Cognito public JSON API, Scanner API và Events API; được inject MockClient trong test. |
| flutter_appauth | ^13.2.0 | 13.2.0 | Được khai báo và plugin Android xuất hiện trong GeneratedPluginRegistrant. Không thấy import hoặc lời gọi Dart trong lib; luồng đăng nhập thực tế hiện gọi Cognito JSON API trực tiếp qua http, không đi qua AppAuth/Hosted UI. |
| cupertino_icons | ^1.0.8 | 1.0.9 | Được khai báo; tìm kiếm lib không thấy import trực tiếp. |

Development dependencies: flutter_test từ Flutter SDK dùng cho unit/widget test; flutter_lints ^6.0.0 được khóa ở 6.0.0 cho phân tích mã. Các package còn lại trong pubspec.lock chủ yếu là dependency bắc cầu hoặc Flutter SDK, không phải thư viện nghiệp vụ được app gọi trực tiếp.

Căn cứ: [pubspec.yaml, dòng 32](../../pubspec.yaml#L32), [pubspec.lock, dòng 44](../../pubspec.lock#L44), [pubspec.lock, dòng 73](../../pubspec.lock#L73), [pubspec.lock, dòng 107](../../pubspec.lock#L107), [pubspec.lock, dòng 187](../../pubspec.lock#L187), [GeneratedPluginRegistrant.java, dòng 16](../../android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java#L16).

## Cơ chế quản lý trạng thái và điều hướng

- CloudGuardStore kế thừa ChangeNotifier; các màn hình lắng nghe bằng AnimatedBuilder. Không thấy Provider, Riverpod, Bloc hoặc GetX được khai báo/dùng.
- MainScreen điều hướng giữa Dashboard, IAM, Analyzer, Alerts và History bằng NavigationBar + IndexedStack.
- Màn hình đăng ký được mở bằng Navigator.push và trả kết quả về login qua Navigator.pop.
- Inventory item, finding và scan detail dùng ModalBottomSheet; CoverageSection dùng ExpansionTile để mở rộng thông tin.
- Store giữ dữ liệu nghiệp vụ trong bộ nhớ phiên. Khi sign-out, phiên/token bị xóa; store cũ dispose và bỏ response đến muộn nhờ session generation.

Căn cứ: [lib/state/cloudguard_store.dart, dòng 11](../../lib/state/cloudguard_store.dart#L11), [lib/main.dart, dòng 183](../../lib/main.dart#L183), [lib/main.dart, dòng 487](../../lib/main.dart#L487), [lib/main.dart, dòng 558](../../lib/main.dart#L558), [lib/screens/scan_history_page.dart, dòng 122](../../lib/screens/scan_history_page.dart#L122), [lib/widgets/coverage_section.dart, dòng 59](../../lib/widgets/coverage_section.dart#L59).

## Gọi API, JSON và lỗi mạng

- CognitoRegistrationService gửi HTTP POST đến cognito-idp.<region>.amazonaws.com với Content-Type application/x-amz-json-1.1 và X-Amz-Target operation.
- ScannerApiService gửi POST JSON tới /scanner, Authorization Bearer Access Token, timeout mặc định 30 giây; parse body bằng dart:convert, đòi success=true và ánh xạ HTTP 400/401/403/404/405/429/5xx, timeout và socket/client errors sang ScannerApiException.
- CloudWatchTelemetryService gửi POST JSON tới /events, header Authorization Bearer Access Token, timeout 8 giây cho token/HTTP và hàng đợi riêng.
- JSON được parse bằng jsonDecode, model factory fromJson và helper readJsonMap/readInt/readDateTime. Các API lỗi không thay bằng fixtures runtime.
- Cognito registration/auth timeout 15 giây; kiểm tra con số này trong CognitoRegistrationService._invoke.

Căn cứ: [lib/services/cognito_registration_service.dart, dòng 28](../../lib/services/cognito_registration_service.dart#L28), [lib/services/scanner_api_service.dart, dòng 126](../../lib/services/scanner_api_service.dart#L126), [lib/services/cloudwatch_telemetry_service.dart, dòng 87](../../lib/services/cloudwatch_telemetry_service.dart#L87), [lib/models/json_value.dart, dòng 5](../../lib/models/json_value.dart#L5).

## Cognito và phiên token

App sử dụng Cognito User Pool API bằng public App Client. Sign-in dùng USER_PASSWORD_AUTH; refresh dùng REFRESH_TOKEN_AUTH; đăng ký/xác nhận/gửi lại mã dùng SignUp, ConfirmSignUp, ResendConfirmationCode. Access Token, ID Token và Refresh Token hiện chỉ nằm trong CognitoSession ở RAM; không thấy persistent secure-storage package hoặc database local. AppAuth không phải luồng hiện hành.

Khi Access Token còn dưới 60 giây tới hạn, service gọi refresh; một Future refresh dùng chung để tránh nhiều refresh song song. Khi refresh lỗi hoặc sign-out, state token bị xóa. Token gửi Scanner API là Access Token, không phải ID Token. Client giải mã payload JWT để đọc token_use/cognito:groups điều chỉnh UI; bước này không xác minh chữ ký JWT. API Gateway JWT Authorizer/Lambda là bên xác thực bảo mật.

Căn cứ: [lib/services/cognito_auth_service.dart, dòng 7](../../lib/services/cognito_auth_service.dart#L7), [lib/services/cognito_auth_service.dart, dòng 39](../../lib/services/cognito_auth_service.dart#L39), [lib/services/cognito_auth_service.dart, dòng 48](../../lib/services/cognito_auth_service.dart#L48), [lib/services/cognito_auth_service.dart, dòng 157](../../lib/services/cognito_auth_service.dart#L157), [lib/services/cognito_registration_service.dart, dòng 50](../../lib/services/cognito_registration_service.dart#L50).

## RBAC giao diện

UI đọc claim cognito:groups trong Access Token và ánh xạ sang admin, auditor, none. Admin thấy tab Inventory, có nút scan; Auditor chỉ xem kết quả đã lưu; tài khoản none nhận màn hình từ chối. app_started/client_error cũng bị giới hạn cho Admin/Auditor; quyền thật do Backend kiểm tra lại.

Căn cứ: [lib/models/cloudguard_role.dart, dòng 10](../../lib/models/cloudguard_role.dart#L10), [lib/main.dart, dòng 493](../../lib/main.dart#L493), [lib/main.dart, dòng 611](../../lib/main.dart#L611), [backend/iam-scanner/authorization.py, dòng 111](../../backend/iam-scanner/authorization.py#L111).

## Telemetry bất đồng bộ và khử trùng lỗi

Sự kiện được serialize theo hàng đợi của phiên, tối đa 32 sự kiện chờ; request token và HTTP mỗi bước tối đa 8 giây. Luồng scan gọi telemetry bằng unawaited nên không chờ request telemetry hoàn tất. Khi session generation đổi, telemetry cũ bị bỏ. Queue không retry vô hạn và không bảo đảm exactly-once.

FlutterErrorMonitor giữ fingerprint cục bộ từ loại exception, thông điệp đã chuẩn hóa, library và stack location; cùng fingerprint chỉ gửi client_error tối đa một lần trong 60 giây/phiên, bộ nhớ tối đa 128 fingerprints. Chẩn đoán debug vẫn ghi exception/stack đã che các mẫu thông tin nhạy cảm và handler gọi FlutterError.presentError để giữ báo lỗi mặc định.

Căn cứ: [lib/services/cloudwatch_telemetry_service.dart, dòng 21](../../lib/services/cloudwatch_telemetry_service.dart#L21), [lib/services/cloudwatch_telemetry_service.dart, dòng 57](../../lib/services/cloudwatch_telemetry_service.dart#L57), [lib/services/flutter_error_monitor.dart, dòng 8](../../lib/services/flutter_error_monitor.dart#L8), [lib/services/flutter_error_monitor.dart, dòng 135](../../lib/services/flutter_error_monitor.dart#L135), [lib/main.dart, dòng 50](../../lib/main.dart#L50).

## Những điều không thấy trong implementation

Không thấy AWS SDK Flutter, Amplify, package quản lý state ngoài Flutter SDK, secure local token storage, code generation JSON, hoặc package chart được gọi ở đồ thị màn hình chính. flutter_appauth/cupertino_icons được khai báo nhưng không tham gia luồng nghiệp vụ hiện hành. risk_models.dart và các common widgets kiểu demo là code cũ không thấy route hiện hành import.


## Bản đồ import trực tiếp theo file

| Package | File app thực sự import | Ghi chú |
|---|---|---|
| material_ui 1.12.0 | lib/main.dart; lib/models/risk_models.dart; lib/screens/alerts_page.dart, analyzer_page.dart, cognito_signup_screen.dart, dashboard_page.dart, scan_history_page.dart, users_page.dart; lib/theme/app_colors.dart; lib/widgets/backend_state_widgets.dart, common_widgets.dart, coverage_section.dart, risk_detail_sheet.dart, risk_donut_chart.dart | Package xuất Material widgets; một số file cũ như risk_models/common_widgets/risk_donut_chart không nằm trong import graph của MainScreen hiện hành. |
| http 1.6.0 | lib/services/cognito_registration_service.dart; lib/services/scanner_api_service.dart; lib/services/cloudwatch_telemetry_service.dart | Dùng network production; MockClient từ http/testing.dart dùng trong test. |
| flutter_appauth 13.2.0 | Không có import/call trong lib; Android generated registrant thêm FlutterAppauthPlugin | Package native có mặt do dependency, nhưng không được dùng để đăng nhập trong luồng Flutter hiện tại. |
| cupertino_icons 1.0.9 | Không tìm thấy import trong lib | Direct dependency còn khai báo. |
| flutter_test | Cả 9 file Dart trong test/ | Test widget/unit, dùng MockClient/fixtures theo test cụ thể. |
| flutter_lints 6.0.0 | analysis_options.yaml | Bật cấu hình flutter_lints/flutter.yaml; không tham gia runtime. |

Nguồn import: tìm kiếm import statement trong lib/ và test/; package version đối chiếu pubspec.lock. Native plugin registration: [GeneratedPluginRegistrant.java, dòng 19](../../android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java#L19). Cấu hình lint: [analysis_options.yaml, dòng 10](../../analysis_options.yaml#L10).
