# Báo cáo nghiệm thu kỹ thuật CloudGuard – Giai đoạn 15

Ngày lập: 16/12/2026  
Workspace: `D:\cloudguard-main`  
Mục tiêu xác minh cục bộ: Flutter 3.50.1 Stable, Dart 3.14.0.

## Phạm vi và cách đọc kết quả

Không gọi API AWS, không thay đổi AWS và không sửa source Lambda trong giai đoạn này. Các test tự động dùng HTTP mock và dữ liệu JSON kiểm thử. Kết quả AWS ở phần sau chỉ được ghi nhận là thông tin người dùng đã cung cấp. Không có CloudWatch export hoặc bản ghi thiết bị được lưu kèm báo cáo để xác minh độc lập.

## Kiến trúc

```text
CloudGuard Flutter Android
  ├─ Amazon Cognito User Pool: đăng ký, xác nhận, đăng nhập, refresh token
  └─ API Gateway HTTP API, Cognito JWT Authorizer
       ├─ POST /scanner → CloudGuard-IAM-Scanner 4.0.0
       │                    ├─ IAM inventory và risk analysis
       │                    └─ DynamoDB CloudGuard-Scan-History
       └─ POST /events  → CloudGuard-CW-Ingestion 1.0.0
                            ├─ CloudWatch Logs
                            └─ CloudGuard/Monitoring:ScanFailedCount
```

Source Backend đã được đồng bộ từ `CloudGuard-Backend-Source-20261215-105913.zip`. SHA256 archive là `5945894e2783558754eaf702c9b0c4f19092164fee7cd9ca1dfef18c88e824b6`. Sáu file Python đều qua AST parse và hash đích khớp file trong ZIP. `backend/cognito-pre-signup` được giữ nguyên.

## Chức năng và quyền

| Chức năng | Admin | Auditor | Tài khoản thường | Kết quả kiểm tra trong giai đoạn này |
|---|---:|---:|---:|---|
| Cognito sign-in/session | Có | Có | Có thể đăng nhập | Test dịch vụ Cognito cục bộ đạt; AWS không được gọi |
| IAM Inventory | Có | Không | Không | Parser và request được test với HTTP mock |
| IAM Risk Scan | Có | Không | Không | Store/API/telemetry regression tests đạt; không quét AWS |
| Latest, History, Detail | Có | Có | Không | Parser, phân trang, rỗng/lỗi mạng được test cục bộ |
| `app_started` telemetry | Có | Có | Không | Đã thêm test role gating |
| `client_error` telemetry | Có | Có | Không | Chỉ loại lỗi được gửi, có khử trùng và test quyền |
| `alert_read` telemetry | Có | Có | Không | Được phát khi mở finding theo code; test dùng mock |
| `scan_started/completed/failed` | Có | Không | Không | Status và thứ tự được test bằng mock |

Lambda Scanner kiểm tra Access Token và `cognito:groups`. Admin có `inventory`, `scan`, `latest`, `history`, `detail`. Auditor chỉ có quyền đọc `latest`, `history`, `detail`. Người không thuộc hai nhóm bị từ chối. Admin được ưu tiên nếu thuộc cả hai nhóm. Backend vẫn là nơi quyết định quyền cuối cùng.

## Thay đổi đã hoàn thành

- `app_started` chỉ gửi khi claim Cognito có nhóm Admin hoặc Auditor. Cùng điều kiện quyền được áp dụng cho telemetry `client_error`, do Ingestion cũng từ chối role ngoài hai nhóm. Flutter vẫn in lỗi mặc định và ghi chẩn đoán cục bộ debug.
- Inventory parser ghép `source` và `timestamp` từ response envelope vào model nếu `data` không có hai trường đó.
- History chỉ hiển thị trạng thái Backend chưa có bản ghi khi request thành công trả danh sách rỗng. Với lỗi API/mạng, UI hiển thị lỗi và không đưa ra kết luận danh sách rỗng.
- Đã gỡ `alert_resolved` khỏi enum Flutter sau khi xác nhận không có nơi gọi. Lambda cũng không hỗ trợ event này.
- README được cập nhật để phản ánh contract và giới hạn đã xác minh.

## Kiểm thử tự động cục bộ

| Hạng mục | Kết quả | Bằng chứng |
|---|---|---|
| `flutter analyze` | PASS | `No issues found` |
| `flutter test` | PASS — 55/55 | Toàn bộ test suite chạy cục bộ, gồm test hiện có và regression tests |
| `flutter build apk --debug` | PASS | Gradle `assembleDebug` tạo APK ở đường dẫn bên dưới |
| Inventory envelope fields | PASS | Test API service xác nhận `source` và `timestamp` từ response root |
| History empty vs lỗi mất kết nối | PASS | Hai widget tests xác nhận empty state và network error riêng biệt |
| Telemetry role gating | PASS | Test Admin, Auditor, nhóm khác và không có nhóm; test ngăn gửi `client_error` khi không có quyền |
| API, RBAC, token, refresh và session | PASS cục bộ | Các test hiện hành dùng token và HTTP giả lập; không xác minh Cognito live trong lượt này |
| Credential pattern scan | PASS có giới hạn | Không tìm thấy AWS key/password pattern trong `lib`, `backend`, `android`; đây là tìm kiếm theo mẫu, không phải bảo đảm phát hiện mọi bí mật |

Không test nào trong bảng trên kết nối AWS. Các test sử dụng HTTP mock không chứng minh AWS đã nhận request.

## Kiểm thử thực tế AWS đã được cung cấp

Người dùng báo cáo trước giai đoạn này rằng ứng dụng Android đã được thử với Admin, Auditor và tài khoản chưa được cấp quyền, và CloudWatch hiển thị 0 `client_error` trong phiên ngày 16/12/2026. Thông tin này được ghi nhận là **user-provided**, chưa có log CloudWatch, ảnh chụp hoặc biên bản kiểm thử đính kèm workspace để đối chiếu độc lập.

Các thay đổi ở giai đoạn 15 làm thay đổi việc gửi telemetry và parsing Inventory. Vì vậy, kết quả phiên AWS trước đó không xác nhận các thay đổi mới này. Chưa kiểm thử lại trên Android/AWS sau khi tạo APK cuối.

## APK cuối

- File: `build/app/outputs/flutter-apk/app-debug.apk`
- Kích thước: 198.149.677 byte
- SHA256: `a7cfdc7e781d13ccd1ba1cc7d47fbeb590f9d98d3638d63ea845e8056453d428`
- Loại gói: Debug APK; chưa ký release và không thay đổi signing configuration.

## Hạn chế và nội dung chưa xác minh

- Không gọi AWS trong giai đoạn này. Phiên đăng nhập, inventory thật, scan thật, DynamoDB, Logs, metric và API Gateway chưa được kiểm thử lại với APK mới.
- Luồng đăng ký và xác nhận email Cognito không được chạy lại trong giai đoạn 15. Các test Cognito hiện hành tập trung sign-in, refresh token và sign-out bằng dịch vụ/mock.
- Không xác minh runtime, memory, timeout, execution role, env vars, API Gateway integration/JWT configuration đang triển khai. Source ZIP không kèm IaC hoặc deployment settings.
- IAM analyzer dùng điểm heuristic CloudGuard, chưa phân tích toàn bộ Effective Permissions hoặc chính sách IAM Group; bỏ qua một số role không thuộc `STANDARD`. `ScanFailedCount` là metric do client báo cáo.
- Alarm/notification ngoài AWS và dữ liệu dashboard không được kiểm tra trong lượt này.
- Rà soát khóa dùng regex trong thư mục runtime. Các test có chuỗi token giả lập để kiểm thử, không phải thông tin xác thực AWS. Cognito User Pool/App Client ID là cấu hình công khai của client.
- Tài khoản không thuộc Admin/Auditor vẫn có thể đăng nhập Cognito, nhưng không dùng chức năng Scanner và không gửi `app_started`/`client_error` đến Ingestion.

## Điều kiện trước khi triển khai lại

1. Đối chiếu Lambda đang dùng với source đã đồng bộ, xác nhận handler `lambda_function.lambda_handler` và Python runtime tương thích.
2. Với Scanner, xác nhận `SCAN_HISTORY_TABLE`, `TARGET_ACCOUNT_ID`, quyền IAM đọc cần thiết và quyền DynamoDB `Query`, `GetItem`, `PutItem` trên đúng bảng.
3. Với Ingestion, xác nhận quyền ghi CloudWatch Logs và `cloudwatch:PutMetricData` cho namespace `CloudGuard/Monitoring`.
4. Xác nhận API Gateway vẫn dùng HTTP API v2.0, route `POST /scanner` và `POST /events`, Cognito JWT Authorizer, issuer/audience và stage mong muốn.
5. Đóng gói các module Scanner cùng cấp trong ZIP với `lambda_function.py`; Ingestion gồm `lambda_function.py` ở gốc gói. Kiểm tra cấu hình hiện tại trước khi upload hoặc publish.
6. Cài APK debug và kiểm tra Admin, Auditor, tài khoản thường, Inventory timestamp/source, History rỗng và lỗi mạng. Nếu muốn kiểm tra scan thật, thực hiện có chủ đích vì nó có thể tạo bản ghi DynamoDB.
7. Xác minh CloudWatch sau phiên mới: event `app_started` cho Admin/Auditor, không có event cho tài khoản thường, và không có lỗi 403 phát sinh từ telemetry bị gửi sai role.

Không có tài nguyên AWS nào được tạo hoặc thay đổi khi lập báo cáo này.
