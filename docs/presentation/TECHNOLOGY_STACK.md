# Công nghệ và thư viện

## Phiên bản

| Thành phần | Bằng chứng |
|---|---|
| Flutter | 3.50.1 Stable theo biên bản môi trường nghiệm thu trước; không chạy lệnh phiên bản trong lượt này |
| Dart | 3.14.0 ghi trong biên bản; pubspec yêu cầu SDK ^3.14.0 |
| Ứng dụng | 1.0.0+1 |
| Android | Flutter embedding; MainActivity Kotlin; Gradle Kotlin DSL; Java/Kotlin JVM target 17; INTERNET permission |
| Android Gradle Plugin / Kotlin / Gradle wrapper | 9.3.1 / 2.4.20 / 9.5 |
| Python/Boto3 runtime | Import Boto3/Botocore nhưng repo không pin Python runtime hoặc SDK version; ZIP không có requirements.txt |

Căn cứ: [pubspec.yaml](../../pubspec.yaml#L19), [settings.gradle.kts](../../android/settings.gradle.kts#L20), [app build.gradle.kts](../../android/app/build.gradle.kts#L7), [MainActivity.kt](../../android/app/src/main/kotlin/com/example/cloudguard/MainActivity.kt), [AndroidManifest.xml](../../android/app/src/main/AndroidManifest.xml#L2), [Gradle wrapper](../../android/gradle/wrapper/gradle-wrapper.properties#L5).

## Flutter dependencies: khai báo và sử dụng

| Package | Constraint → resolved | Vai trò và nơi dùng |
|---|---|---|
| material_ui | ^1.1.0 → 1.12.0 | Widgets, layout, theme, navigation; import trong main, screens, theme, widgets |
| http | ^1.6.0 → 1.6.0 | Cognito registration/auth, Scanner API, Telemetry; MockClient trong test |
| flutter_appauth | ^13.2.0 → 13.2.0 | Khai báo và native registration có mặt; không import/gọi trong Dart lib, không phải luồng Cognito đang dùng |
| cupertino_icons | ^1.0.8 → 1.0.9 | Khai báo; không tìm thấy import trực tiếp trong lib |
| flutter_test | Flutter SDK | Unit/widget tests trong test/ |
| flutter_lints | ^6.0.0 → 6.0.0 | Static analysis qua analysis_options.yaml; không phải runtime |

Căn cứ version: [pubspec](../../pubspec.yaml#L32), [lock Cupertino](../../pubspec.lock#L44), [AppAuth](../../pubspec.lock#L73), [lints](../../pubspec.lock#L89), [HTTP](../../pubspec.lock#L107), [material_ui](../../pubspec.lock#L187), [lint config](../../analysis_options.yaml#L10).

## Kiến trúc Android/Flutter

- UI: package material_ui, screens tại lib/screens và điểm vào lib/main.dart.
- State: CloudGuardStore kế thừa ChangeNotifier; AnimatedBuilder lắng nghe; không thấy Provider/Riverpod/Bloc/GetX.
- Navigation: NavigationBar + IndexedStack; Navigator cho đăng ký; bottom sheet cho chi tiết.
- HTTP: package http; Scanner timeout 30s, Cognito 15s, Telemetry 8s.
- JSON: dart:convert/jsonDecode, model factory và helper trong lib/models.
- Mạng/lỗi: ánh xạ status HTTP, timeout/socket/client errors và JSON hỏng; không thay API lỗi bằng mock runtime.
- Cognito: service gọi User Pool JSON API trực tiếp; USER_PASSWORD_AUTH, REFRESH_TOKEN_AUTH; đăng ký dùng SignUp/ConfirmSignUp/ResendConfirmationCode.
- Session/token: access/ID/refresh token trong RAM; refresh khi access token còn khoảng 60 giây; không thấy secure-storage dependency.
- RBAC: client đọc cognito:groups để điều chỉnh UI; Admin ưu tiên; backend là nguồn quyết định. Client decode claims nhưng không xác minh chữ ký JWT.
- Telemetry: queue async có giới hạn theo session; scan không chờ request telemetry; không đảm bảo exactly-once.
- FlutterError: chẩn đoán debug giữ FlutterError.presentError; fingerprint cục bộ dedupe client_error 60s, tối đa 128 mục/session.

Căn cứ: [main.dart](../../lib/main.dart#L469), [store](../../lib/state/cloudguard_store.dart#L11), [auth](../../lib/services/cognito_auth_service.dart#L39), [registration](../../lib/services/cognito_registration_service.dart#L28), [Scanner API](../../lib/services/scanner_api_service.dart#L38), [Telemetry](../../lib/services/cloudwatch_telemetry_service.dart#L52), [error monitor](../../lib/services/flutter_error_monitor.dart#L8).

## Python backend modules và thư viện

| File | Imports chính | Trách nhiệm |
|---|---|---|
| iam-scanner/authorization.py | json | Đọc identity/claims, Cognito groups và authorize action |
| iam-scanner/iam_inventory.py | boto3 | IAM client/paginator; inventory users, roles, groups, policies; phân loại role |
| iam-scanner/lambda_function.py | json, logging, base64, datetime, uuid, botocore.exceptions.ClientError và modules nội bộ | Parse HTTP API event, dispatch action, response/error |
| iam-scanner/risk_analyzer.py | datetime, ClientError, iam_inventory | R01–R10, findings, score, coverage/status |
| iam-scanner/scan_repository.py | os, json, boto3, Decimal, DynamoDB Key | Serialize/deserialize; PutItem, Query/GetItem |
| cw-ingestion/lambda_function.py | base64, json, re, uuid, datetime, boto3, botocore Config | Validate claims/event/payload, filter metadata, logs, metric |
| cognito-pre-signup/lambda_function.py | boto3 | Trigger source kiểm email trùng bằng Cognito ListUsers |

Boto3/Botocore là AWS SDK for Python, không phải AWS Service. Source Pre-SignUp và CW Ingestion là hai Lambda khác chức năng; source Pre-SignUp trong repo không chứng minh trigger live đang gắn vào pool. Không có IaC, requirements hoặc pin runtime trong Backend ZIP.

Căn cứ: [authorization](../../backend/iam-scanner/authorization.py#L1), [inventory](../../backend/iam-scanner/iam_inventory.py#L2), [scanner handler](../../backend/iam-scanner/lambda_function.py#L1), [risk](../../backend/iam-scanner/risk_analyzer.py#L1), [repository](../../backend/iam-scanner/scan_repository.py#L1), [ingestion](../../backend/cw-ingestion/lambda_function.py#L1), [Pre-SignUp](../../backend/cognito-pre-signup/lambda_function.py#L1), [backend README](../../backend/README.md#L22).

## Không suy diễn dependency

Không thấy AWS SDK/Amplify trong Flutter. flutter_appauth và cupertino_icons chỉ được khai báo theo import graph hiện hành. Không gán version Boto3/Python runtime dựa trên máy phát triển; source package không nêu version deploy.
