# 03. Kiến trúc AWS và vai trò dịch vụ

## Tổng quan

CloudGuard chia thành app Flutter, Cognito, API Gateway HTTP API và hai Lambda nghiệp vụ. Scanner Lambda đọc IAM, tính findings/score rồi lưu kết quả vào DynamoDB. Telemetry Lambda nhận một tập event giới hạn, ghi JSON vào log và phát ScanFailedCount cho scan_failed.

Region được ghi trong source là ap-southeast-2. API Base URL và routes nằm trong service Flutter. Cấu hình triển khai AWS đầy đủ (IaC, Lambda role, runtime/memory/timeout, environment, API authorizer issuer/audience) không nằm trong Backend ZIP. Vì vậy, phần “đã thiết lập” dưới đây phân biệt cấu hình source/tài liệu với những thông tin được cung cấp về môi trường AWS; không coi việc đọc source là bằng chứng cấu hình Console hiện tại.

## Bảng dịch vụ

| Dịch vụ | Vai trò/tài nguyên | Input → Output | Kết nối | Bảo mật và lý do phù hợp | Mức độ có bằng chứng |
|---|---|---|---|---|---|
| Amazon Cognito User Pools | Đăng ký, mã xác nhận, đăng nhập, Access/ID/Refresh token; nhóm CloudGuard-Admins và CloudGuard-Auditors | SignUp/ConfirmSignUp/InitiateAuth → mã xác nhận hoặc token/claims | App Flutter gọi Cognito JSON API; Access Token đi đến API Gateway | Public App Client không chứa secret; không cần AWS Access Key trong app. Group claim chỉ phục vụ UI; server xác thực. Phù hợp quản lý danh tính ứng dụng. | Pool ID/region/client config có trong CognitoAuthService; cấu hình User Pool/nhóm thực tế được mô tả trong tài liệu và kết quả người dùng cung cấp, chưa mở Console ở giai đoạn này. |
| Amazon API Gateway HTTP API | Cổng /scanner và /events; tiếp nhận JWT Bearer | POST JSON + Access Token → claim context/HTTP response | Flutter → HTTP API → Lambda integration | JWT Authorizer theo kiến trúc/tài liệu; Lambda còn kiểm tra claim và RBAC. Tránh để app gọi IAM trực tiếp. | Routes/base URL có trong source Flutter; Lambda đòi HTTP API v2 claims. Authorizer config đang triển khai chưa được kiểm tra trực tiếp. |
| AWS Lambda – CloudGuard-IAM-Scanner | Inventory, 10 rule, score, latest/history/detail | action inventory/scan/latest/history/detail → JSON | API Gateway → Lambda → Boto3 IAM và repository DynamoDB | Thực thi phía server; code chỉ gọi các thao tác IAM đọc. API nhận role từ verified claims. IAM execution-role policy thực tế không có trong source archive nên không thể chứng nhận least privilege của role. | Source 4.0.0 được đồng bộ/hash/AST kiểm tra theo tài liệu nghiệm thu. Runtime, timeout, memory, role và environment AWS chưa được xác minh ở giai đoạn này. |
| AWS IAM | Nguồn dữ liệu được kiểm kê/đánh giá: users, roles, groups, customer-managed policies, access key/MFA/password policy/root MFA | Các IAM list/get API → inventory, evidence và findings | Scanner Lambda gọi IAM API bằng quyền execution role | Flutter không có quyền IAM trực tiếp. Source hiện không dùng API sửa IAM. Phù hợp phân tích trên service-side credential. Read-only trong source không tự chứng minh policy role triển khai chỉ có quyền đọc. | Có API calls rõ trong iam_inventory.py/risk_analyzer.py; quyền thực tế của Lambda execution role chưa được kiểm tra. Không thấy AssumeRole cho cross-account. |
| Amazon DynamoDB | Bảng lịch sử CloudGuard-Scan-History, partition account_id, sort scan_key | Scan record → PutItem; history/latest/detail → Query/Get | Scanner Lambda → DynamoDB; Flutter chỉ qua Scanner API | Mọi truy vấn đi qua Lambda, không nhúng DynamoDB credential/client vào app. Lưu scan metadata, score, counts, findings, coverage/errors và inventory summary. | Tên bảng/schema được ghi trong README và source đọc SCAN_HISTORY_TABLE, TARGET_ACCOUNT_ID. Cấu hình Console/backup/encryption/retention chưa xác minh trực tiếp. |
| Amazon CloudWatch | Lambda logs/structured telemetry, namespace CloudGuard/Monitoring metric ScanFailedCount; dashboard/alarm được tài liệu ghi nhận | Event đã validate → JSON log; scan_failed → Metric Count = 1 | Flutter → API Gateway → Ingestion Lambda → CloudWatch Logs + PutMetricData; Dashboard/Alarm đọc metric | Ingestion chỉ giữ metadata allowlist; không log raw event/token/stack trace. Metric chỉ client-report. Không khẳng định cảnh báo là bằng chứng độc lập về lỗi. | Ingestion source có log và put_metric_data. Dashboard/Alarm names/status được báo trong tài liệu/người dùng; không truy vấn Console. Notification destination chưa có bằng chứng. |

Căn cứ: [lib/services/cognito_auth_service.dart, dòng 69](../../lib/services/cognito_auth_service.dart#L69), [lib/services/scanner_api_service.dart, dòng 25](../../lib/services/scanner_api_service.dart#L25), [backend/iam-scanner/authorization.py, dòng 63](../../backend/iam-scanner/authorization.py#L63), [backend/iam-scanner/iam_inventory.py, dòng 2](../../backend/iam-scanner/iam_inventory.py#L2), [backend/iam-scanner/scan_repository.py, dòng 14](../../backend/iam-scanner/scan_repository.py#L14), [backend/cw-ingestion/lambda_function.py, dòng 19](../../backend/cw-ingestion/lambda_function.py#L19), [backend/cw-ingestion/lambda_function.py, dòng 430](../../backend/cw-ingestion/lambda_function.py#L430).

## API contracts chính

### Scanner API

Endpoint: POST /scanner. Flutter gửi Content-Type application/json và Authorization: Bearer <Access Token>. Body action inventory, scan, latest, history hoặc detail. History gửi limit/cursor từ response Backend; detail yêu cầu scan_key. Scan response chứa analysis và storage.saved; Flutter chỉ báo scan_completed khi backend xác nhận saved=true. PARTIAL giữ score null.

Inventory data gồm summary/users/roles/groups/policies. source và timestamp là envelope-level values; parser Flutter đưa chúng vào model inventory. History trả items/count/has_more/next_cursor; detail trả bản ghi đầy đủ. Không tự tính lại score hoặc tự tạo cursor.

Căn cứ: [lib/services/scanner_api_service.dart, dòng 44](../../lib/services/scanner_api_service.dart#L44), [lib/services/scanner_api_service.dart, dòng 72](../../lib/services/scanner_api_service.dart#L72), [lib/services/scanner_api_service.dart, dòng 104](../../lib/services/scanner_api_service.dart#L104), [backend/iam-scanner/lambda_function.py, dòng 22](../../backend/iam-scanner/lambda_function.py#L22), [backend/iam-scanner/lambda_function.py, dòng 175](../../backend/iam-scanner/lambda_function.py#L175).

### Telemetry API

Endpoint: POST /events. Event allowlist: app_started, scan_started, scan_completed, scan_failed, alert_read, client_error. Root payload gồm eventName, status, source=android, UTC timestamp, metadata object; durationMs tùy chọn. Ingestion kiểm tra JWT claims/group, làm sạch metadata theo event. scan_failed và client_error chuẩn hóa status=error; event còn lại success. Chỉ scan_failed gửi ScanFailedCount, không Dimensions. alert_resolved không được hỗ trợ.

Căn cứ: [lib/services/cloudwatch_telemetry_service.dart, dòng 8](../../lib/services/cloudwatch_telemetry_service.dart#L8), [backend/cw-ingestion/lambda_function.py, dòng 28](../../backend/cw-ingestion/lambda_function.py#L28), [backend/cw-ingestion/lambda_function.py, dòng 347](../../backend/cw-ingestion/lambda_function.py#L347), [backend/cw-ingestion/lambda_function.py, dòng 430](../../backend/cw-ingestion/lambda_function.py#L430).

## AWS Service, SDK và công cụ triển khai

- **AWS Services:** Cognito, API Gateway, Lambda, IAM, DynamoDB và CloudWatch là dịch vụ quản lý trên AWS.
- **AWS SDK:** Boto3 trong Python Lambda gọi IAM, DynamoDB và CloudWatch. Boto3 không phải AWS Service.
- **HTTP client:** Flutter dùng package http; Cognito User Pool API được gọi trực tiếp theo JSON protocol. Không thấy AWS SDK Flutter.
- **UI/framework:** Flutter, Dart và package material_ui cung cấp widget; đây không phải công cụ triển khai AWS.
- **Build Android:** Flutter Gradle plugin, Android Gradle Plugin, Kotlin Gradle Plugin và Gradle Wrapper tạo app/APK. Đây không triển khai Lambda hay AWS API.
- **Triển khai backend:** README hướng dẫn đóng ZIP thủ công theo từng Lambda; archive không có IaC, CloudFormation, Terraform hoặc CDK.

Không có căn cứ source trong workspace để nói CloudGuard dùng CloudTrail, SNS, S3, Security Hub hoặc AWS Config. Không đưa các dịch vụ này vào kiến trúc slide.

## Triển khai lại: điều kiện phải đối chiếu trước

1. Dùng source Lambda đúng handler và runtime tương thích; Scanner phải đóng gói đủ 5 module Python ở cùng cấp, Ingestion có lambda_function.py ở gốc ZIP.
2. Scanner cần biến SCAN_HISTORY_TABLE và TARGET_ACCOUNT_ID; role cần quyền IAM đọc các API được gọi và DynamoDB query/get/put đúng bảng.
3. Ingestion cần log output và cloudwatch:PutMetricData cho CloudGuard/Monitoring.
4. API Gateway cần POST /scanner, POST /events, payload v2.0 và JWT Authorizer sử dụng đúng issuer/audience; không thay đổi hoặc triển khai lại chỉ dựa trên source archive.
5. Đối chiếu Cognito App Client public, auth flow USER_PASSWORD_AUTH/REFRESH_TOKEN_AUTH và nhóm người dùng.
6. Đóng gói/install APK chỉ sau khi cập nhật URL/Pool config cho môi trường mục tiêu. Không thay secrets bằng cách hardcode.

Thông tin này dựa trên [backend/README.md, dòng 24](../../backend/README.md#L24) và [backend/README.md, dòng 34](../../backend/README.md#L34); đây là checklist, không phải hành động triển khai đã thực hiện.

## Python source map và module thực sự dùng

### IAM Scanner

| File | Trách nhiệm |
|---|---|
| authorization.py | Đọc claims ở requestContext.authorizer.jwt.claims; yêu cầu token_use=access và sub; chuẩn hóa cognito:groups; xác định ADMIN/AUDITOR/USER và allowlist action. |
| iam_inventory.py | Tạo Boto3 IAM client; paginator cho Users/Roles/Groups/Local Policies; chuẩn hóa fields và phân loại role bằng path; trả summary + inventory. |
| lambda_function.py | Entry point HTTP API v2; kiểm POST/body/action; tạo JSON response/status; dispatch inventory/scan/history/detail/latest; phối hợp authorization, IAM, analyzer, repository. |
| risk_analyzer.py | Thực thi R01–R10; gom lỗi thay vì bỏ qua; đếm finding/severity; tính heuristic score, trạng thái và coverage. |
| scan_repository.py | Đọc SCAN_HISTORY_TABLE/TARGET_ACCOUNT_ID; đổi Python/Decimal cho DynamoDB; lưu scan có conditional put; query history/latest/detail bằng account_id/scan_key. |

### CloudWatch Ingestion và Cognito Pre-SignUp

- backend/cw-ingestion/lambda_function.py là một Lambda độc lập: kiểm HTTP API v2/POST, claims và role; validate body/timestamp/event; lọc metadata theo allowlist; chuẩn hóa status; ghi JSON log; chỉ scan_failed phát ScanFailedCount.
- backend/cognito-pre-signup/lambda_function.py là trigger khác: với PreSignUp_SignUp, gọi Cognito ListUsers theo email; từ chối duplicate bằng EMAIL_ALREADY_REGISTERED. Source này không xử lý telemetry; deployment attachment chưa xác minh.

### Thư viện Python

| Nhóm | Module được import trong source | Dùng để |
|---|---|---|
| Python standard library | base64, json, logging, os, re, uuid, datetime/timezone, decimal.Decimal | Decode API body, JSON, logs, environment config, validation, UUID, timestamps, DynamoDB number conversion |
| AWS SDK | boto3 | AWS IAM client, DynamoDB resource/table, CloudWatch client, Cognito IDP client trong Pre-SignUp |
| AWS SDK support | botocore.exceptions.ClientError; botocore.config.Config; boto3.dynamodb.conditions.Key | Xử lý lỗi service, timeout/retry config cho Ingestion, query key condition |
| Nội bộ project | authorization, iam_inventory, risk_analyzer, scan_repository | Tách quyền, kiểm kê, phân tích và persistence khỏi Lambda entry point |

Backend README ghi archive không có requirements.txt, Python tests hoặc IaC. Boto3/Botocore được cung cấp bởi Lambda runtime hoặc package deploy tùy runtime thực tế; runtime đang chạy chưa được xác minh tại Giai đoạn 16.

Căn cứ: [authorization.py, dòng 63](../../backend/iam-scanner/authorization.py#L63), [iam_inventory.py, dòng 2](../../backend/iam-scanner/iam_inventory.py#L2), [lambda_function.py, dòng 398](../../backend/iam-scanner/lambda_function.py#L398), [risk_analyzer.py, dòng 37](../../backend/iam-scanner/risk_analyzer.py#L37), [scan_repository.py, dòng 14](../../backend/iam-scanner/scan_repository.py#L14), [CW Ingestion, dòng 455](../../backend/cw-ingestion/lambda_function.py#L455), [Pre-SignUp, dòng 13](../../backend/cognito-pre-signup/lambda_function.py#L13).

