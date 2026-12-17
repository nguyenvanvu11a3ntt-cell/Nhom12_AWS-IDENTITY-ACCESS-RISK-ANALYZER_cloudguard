# Backend CloudGuard

Tài liệu này mô tả source Lambda có trong workspace. Không có lệnh nào trong quá trình đồng bộ gọi AWS hoặc triển khai tài nguyên.

## Cấu trúc source

```text
backend/
├── cognito-pre-signup/
│   ├── lambda_function.py
│   └── README.md
├── iam-scanner/
│   ├── authorization.py
│   ├── iam_inventory.py
│   ├── lambda_function.py
│   ├── risk_analyzer.py
│   └── scan_repository.py
└── cw-ingestion/
    └── lambda_function.py
```

Sáu file Python trong `iam-scanner` và `cw-ingestion` được sao chép byte-for-byte từ `CloudGuard-Backend-Source-20261215-105913.zip`. SHA256 archive mong đợi và thực tế là `5945894e2783558754eaf702c9b0c4f19092164fee7cd9ca1dfef18c88e824b6`. CRC của ZIP, AST parse và hash từng file sau khi chép đều đạt. Không có source test, `requirements.txt` hoặc cấu hình hạ tầng trong archive. Thư mục `cognito-pre-signup` được giữ nguyên và không thuộc archive này.

## Thành phần và cấu hình triển khai

| Thư mục | Handler | Vai trò và cấu hình đọc được từ source |
|---|---|---|
| `iam-scanner` | `lambda_function.lambda_handler` | Kiểm kê IAM, phân tích rủi ro và đọc/ghi lịch sử DynamoDB. Bắt buộc biến môi trường `SCAN_HISTORY_TABLE` và `TARGET_ACCOUNT_ID`. |
| `cw-ingestion` | `lambda_function.lambda_handler` | Kiểm tra và ghi telemetry có cấu trúc, phát metric `ScanFailedCount`. Region `ap-southeast-2` được khai báo trong source. |
| `cognito-pre-signup` | Xem tài liệu trong thư mục | Trigger Cognito Pre-SignUp riêng. Không phải Lambda Telemetry. |

Source không mô tả runtime Python, memory, timeout, execution role, ARN tài nguyên, cấu hình API Gateway hoặc các biến môi trường triển khai khác. Hãy đối chiếu các giá trị này với cấu hình hiện hữu trước khi triển khai. Scanner gọi IAM API để liệt kê Users/Roles/Groups/Policies và kiểm tra MFA, login profile, access keys, role/policy, mật khẩu và MFA root. Nó cần các quyền IAM đọc tương ứng cùng quyền DynamoDB `Query`, `GetItem`, `PutItem` trên bảng lịch sử. Ingestion cần quyền ghi log Lambda và `cloudwatch:PutMetricData` cho namespace metric đang dùng. ZIP không chứa IAM policy.

### Đóng gói source để tải lên Lambda

Mỗi ZIP cần chứa các file Python ở thư mục gốc của gói. Scanner phải giữ cả năm module cùng cấp vì `lambda_function.py` import các module còn lại. Ingestion chỉ có một file `lambda_function.py`.

1. Chọn đúng thư mục Lambda trong Explorer.
2. Chọn các file `.py` trong thư mục đó và tạo Compressed ZIP từ các file đã chọn. Không đưa thư mục cha `iam-scanner` hoặc `cw-ingestion` vào bên trong ZIP.
3. Tại cấu hình Lambda hiện có, đối chiếu handler với bảng trên, cấu hình biến môi trường và role theo source/cấu hình đang dùng, sau đó tải gói lên theo quy trình triển khai của nhóm.
4. Kiểm tra package, runtime, quyền và cấu hình trước khi publish. Tài liệu này không khẳng định các thiết lập chưa có trong archive.

Không dùng các bước này để tạo Lambda mới hoặc thay đổi API Gateway. Việc tải code lên Lambda là thao tác triển khai AWS và nằm ngoài lần đồng bộ workspace này.

## API Scanner: `POST /scanner`

API Gateway HTTP API gửi Lambda event payload v2.0. Lambda chỉ nhận `POST`, JSON object trong `body`, và claims tại `requestContext.authorizer.jwt.claims`. Nó yêu cầu `token_use=access` và `sub`. Flutter phải gửi Cognito Access Token trong header `Authorization: Bearer …`; không dùng ID Token. API Gateway/JWT Authorizer xác thực token, Lambda kiểm tra claim và quyền action.

### RBAC thực tế

| Vai trò từ `cognito:groups` | `inventory` | `scan` | `latest` | `history` | `detail` |
|---|---:|---:|---:|---:|---:|
| `CloudGuard-Admins` | Có | Có | Có | Có | Có |
| `CloudGuard-Auditors` | Không | Không | Có | Có | Có |
| Không thuộc hai nhóm | Không | Không | Không | Không | Không |

Admin được ưu tiên nếu claim chứa cả hai nhóm. Tài khoản khác nhận 403 từ Lambda. Thiếu hoặc sai Access Token nhận 401. Giao diện Flutter ẩn thao tác theo role, nhưng quyền cuối cùng do API Gateway/Lambda quyết định.

### Actions và phản hồi

| Action | JSON body | Kết quả trong `data` |
|---|---|---|
| `inventory` | `{"action":"inventory"}` | `summary`, `users`, `roles`, `groups`, `policies` từ IAM |
| `scan` | `{"action":"scan"}` | Inventory, `analysis`, `scan_id` và `storage` |
| `latest` | `{"action":"latest"}` | Bản ghi mới nhất từ DynamoDB hoặc `null` |
| `history` | `{"action":"history","limit":20,"cursor":"<cursor tùy chọn>"}` | `count`, `items`, `has_more`, `next_cursor` |
| `detail` | `{"action":"detail","scan_key":"<scan_key>"}` | Toàn bộ bản ghi theo `scan_key` |

Phản hồi là Lambda proxy object với `statusCode`, `headers` JSON/no-store và `body` JSON. Response body thành công có `success`, `service=CloudGuard-IAM-Scanner`, `version=4.0.0`, `simulated=false`, `action`, `timestamp` và `duration_seconds`, cùng dữ liệu theo action. Các status chính gồm 200, 400, 401, 403, 404, 405 và 500.

Inventory Users/Groups có `id`, `name`, `arn`, `created_at`. Role còn có `path`, `description`, `type` với `SERVICE_LINKED`, `AWS_SYSTEM` hoặc `STANDARD`. Policy là customer managed policy, gồm `attachment_count`, `default_version`, `created_at`. Backend phân loại vai trò theo `path`.

Kết quả scan có `analysis.security_score`, `score_type`, `total_findings`, `severity_counts`, `findings`, `scan_status`, `errors`, `coverage`. Finding có `rule_id`, `severity`, `severity_label`, `resource_type`, `resource_name`, `title`, `description`, `recommendation`, `evidence`. `PARTIAL` đặt `security_score` thành `null`. `storage.saved=true` chỉ được trả khi ghi DynamoDB thành công. Lỗi ghi trả HTTP 500 và `storage.saved=false`.

History dùng `scan_key` làm sort key, sắp xếp mới nhất trước, giới hạn 1–100, mặc định 20. Client tiếp tục bằng `next_cursor` do Backend trả về. Mỗi item history chỉ chiếu các trường summary, không có toàn bộ findings/coverage/errors; lấy bản ghi đầy đủ qua action `detail` bằng `scan_key`. `scan_id` là UUID riêng và không thay thế `scan_key`.

DynamoDB đọc `SCAN_HISTORY_TABLE` và `TARGET_ACCOUNT_ID` khi module khởi tạo. Bảng cần partition key `account_id`, sort key `scan_key`. Source ghi kết quả đầy đủ, truy vấn latest/history/detail bằng consistent read.

### Quy tắc phân tích trong source

`risk_analyzer.py` triển khai R01–R10. Các nhóm kiểm tra gồm MFA và tuổi/sử dụng access key của IAM User, quyền AdministratorAccess, policy wildcard và quyền rộng, trust policy wildcard principal, policy khách hàng chưa gắn, password policy và root MFA. Điểm là heuristic CloudGuard với trọng số CRITICAL 25, HIGH 15, MEDIUM 8, LOW 3; công thức `max(0, 100 - tổng điểm phạt)`. Đây không phải điểm chính thức của AWS.

Coverage thực tế hiện có các khóa `users`, `standard_roles`, `skipped_roles`, `groups_analyzed=false`, `managed_policies_checked`. Analyzer bỏ qua role không thuộc loại `STANDARD`, không phân tích policy hiệu lực đầy đủ và không phân tích policy của IAM Groups. Danh sách lỗi của analyzer là các object chứa thông tin operation/resource/error/message tùy loại lỗi. Flutter đang giữ coverage linh hoạt, nhưng các tên `users` và `standard_roles` hiển thị theo nhãn tổng quát; danh sách `errors` được model Flutter đổi thành chuỗi để hiển thị.

## API Telemetry: `POST /events`

Lambda `CloudGuard-CW-Ingestion` phiên bản `1.0.0` nhận HTTP API v2.0, POST, body tối đa 8 KiB sau giải mã. Yêu cầu claims Access Token `token_use=access` và `sub`. Nhóm Admin/Auditor được phép gửi event. Người dùng không thuộc hai nhóm bị từ chối 403.

Các trường gốc cần có là `eventName`, `status` (`success` hoặc `error`), `source="android"`, `timestamp` ISO-8601 có timezone, `metadata` là object (có thể rỗng). `durationMs` tùy chọn, số nguyên từ 0 đến 3.600.000. Lambda lọc metadata theo event, chuẩn hóa `status` theo `eventName`, ghi JSON có cấu trúc. Chỉ `scan_failed` phát metric `CloudGuard/Monitoring: ScanFailedCount`, Value 1, Unit Count, không dimensions. Đây là metric do client báo cáo.

| Event được Lambda hỗ trợ | Metadata được giữ/kiểm tra | Quyền |
|---|---|---|
| `app_started` | `authProvider="cognito"`, `region="ap-southeast-2"` | Admin/Auditor |
| `scan_started` | `source="scanner_api"` | Admin |
| `scan_completed` | Bắt buộc `scanId` UUID, `scanStatus`, `securityScore`, `findingsCount`, `storageSaved=true`. `PARTIAL` cần score null; `COMPLETED` cần score khác null. | Admin |
| `scan_failed` | Tùy chọn `errorType`, `httpStatus`, `scanId`, `scanStatus` | Admin |
| `alert_read` | Tùy chọn `ruleId` dạng `R` + 2–4 chữ số và `severity` trong CRITICAL/HIGH/MEDIUM/LOW | Admin/Auditor |
| `client_error` | Tùy chọn `errorType` tối đa 80 ký tự, chỉ chữ/số/`_ . -` | Admin/Auditor |

`scan_failed` và `client_error` được chuẩn hóa thành `status=error`; event còn lại thành `success`. `alert_resolved` không thuộc tập hỗ trợ và trả 400; Flutter không khai báo hoặc gửi event này. Lambda response body có `success`, `service`, `version`, `message`, `requestId`, `timestamp`; thường trả 200 khi ghi nhận thành công, 400 cho payload không hợp lệ, 401/403 cho quyền, 405 cho method và 500 khi xử lý lỗi.

### Đối chiếu với Flutter và sai khác

- Scanner action, tên trường inventory/analysis, `scan_key`, `next_cursor`, `storage.saved`, trạng thái PARTIAL và nhóm RBAC khớp cách Flutter gọi/đọc API.
- Inventory Lambda đặt `source` và `timestamp` ở response envelope, bên ngoài `data`. Flutter ghép hai trường đó vào inventory model khi phân tích response.
- Telemetry metadata Flutter gửi cho `app_started`, `scan_started`, `scan_completed`, `scan_failed`, `alert_read`, `client_error` khớp allowlist/kiểu dữ liệu của Lambda. Client chỉ phát `scan_completed` khi lưu được xác nhận. Không có stack trace hoặc nội dung exception trong payload `client_error`.
- Flutter chỉ gửi `app_started` và `client_error` khi Cognito groups có Admin hoặc Auditor. Tài khoản ngoài hai nhóm không phát các telemetry này, phù hợp với Ingestion trả 403 cho role không được cấp quyền. Scanner cũng từ chối tài khoản đó.
- **History và Detail:** danh sách history không chứa findings/coverage/errors theo projection Backend. Flutter mở detail bằng `scan_key`, đây là đường lấy đầy đủ chi tiết và tương thích với source.
- **Coverage/Error presentation:** Backend trả `coverage.users`/`standard_roles` và error objects. Model/UI Flutter chấp nhận cấu trúc đó, nhưng nhãn coverage có thể khái quát và error object hiển thị dưới dạng chuỗi. Đây là khác biệt cách trình bày, không làm hỏng parse API.
- Lambda source không kèm deployment settings, IAM policy, API Gateway configuration hoặc test suite. Tài liệu không xác nhận chúng giống cấu hình AWS hiện hành.

## Kiểm tra tính toàn vẹn source

Sau khi đồng bộ, kiểm tra lại hash bằng PowerShell:

```powershell
$zip = 'D:\cloudguard-main\CloudGuard-Backend-Source-20261215-105913.zip'
Get-FileHash -LiteralPath $zip -Algorithm SHA256
```

Mã nguồn trong ZIP không được chỉnh sửa khi đồng bộ. Đối chiếu từng file bằng SHA256 với archive nếu cần xác minh lại. Không có kiểm thử AWS hoặc triển khai Lambda nào được thực hiện ở bước này.
