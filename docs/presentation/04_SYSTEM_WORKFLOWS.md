# 04. Luồng xử lý hệ thống

Các sơ đồ mô tả source Flutter/Python trong workspace. API Gateway JWT Authorizer, dashboard/alarms và trạng thái AWS triển khai được đối chiếu với báo cáo nghiệm thu/thông tin người dùng; chúng chưa được truy vấn trực tiếp trong Giai đoạn 16.

## 1. Kiến trúc tổng thể

```mermaid
flowchart LR
  App[CloudGuard Android Flutter]
  Cognito[Amazon Cognito User Pool]
  Api[API Gateway HTTP API]
  Scanner[Lambda CloudGuard-IAM-Scanner]
  Ingest[Lambda CloudGuard-CW-Ingestion]
  IAM[AWS IAM API]
  DDB[(DynamoDB Scan History)]
  Logs[CloudWatch Logs]
  Metric[CloudWatch ScanFailedCount]
  Board[Dashboard / Alarm]
  App -->|SignUp / Auth / Refresh| Cognito
  App -->|Access Token, POST /scanner| Api
  App -->|Access Token, POST /events| Api
  Api --> Scanner
  Api --> Ingest
  Scanner -->|List/Get IAM| IAM
  Scanner -->|Put / Query history| DDB
  Ingest -->|Structured log| Logs
  Ingest -->|scan_failed only| Metric
  Metric --> Board
```

## 2. Đăng nhập và xác thực Cognito

```mermaid
sequenceDiagram
  actor U as Người dùng
  participant UI as CloudGuard
  participant C as Cognito User Pool API
  U->>UI: Nhập username/email và password
  UI->>C: InitiateAuth USER_PASSWORD_AUTH
  C-->>UI: Access Token, ID Token, Refresh Token
  UI->>UI: Giữ session trong RAM; đọc group claim để dựng UI
  UI-->>U: Dashboard hoặc thông báo chưa có quyền Scanner
```

Đăng ký dùng SignUp, Cognito gửi mã email nếu pool yêu cầu; app gọi ConfirmSignUp hoặc ResendConfirmationCode. Thành công tạo tài khoản không đồng nghĩa được gán vào Admin/Auditor group. Việc gán nhóm là thao tác quản trị Cognito ngoài UI app. Source Pre-SignUp kiểm tra email trùng nếu trigger đó được gắn vào User Pool; tài liệu workspace không xác minh trạng thái trigger đang hoạt động.

## 3. Access Token qua API Gateway và RBAC

```mermaid
sequenceDiagram
  participant A as CloudGuard Flutter
  participant G as API Gateway JWT Authorizer
  participant L as Lambda
  A->>G: POST JSON + Authorization Bearer Access Token
  G->>G: Xác thực JWT/issuer/audience theo cấu hình API
  G->>L: HTTP API v2 event + JWT claims
  L->>L: Kiểm token_use=access, sub và cognito:groups
  L-->>A: 200 / 400 / 401 / 403 / 404 / 500 JSON
```

Client giải mã claim chưa xác minh chữ ký để ẩn/hiện UI. Backend dùng claims được API authorizer đưa vào event, yêu cầu token_use=access, sub và phân quyền theo cognito:groups. Admin được ưu tiên nếu có cả hai group. Tài khoản thường không được Scanner hoặc Telemetry ingestion cho phép.

| Hành động | Admin | Auditor | Nhóm khác |
|---|---:|---:|---:|
| inventory | Cho phép | Từ chối | Từ chối |
| scan | Cho phép | Từ chối | Từ chối |
| latest | Cho phép | Cho phép | Từ chối |
| history | Cho phép | Cho phép | Từ chối |
| detail | Cho phép | Cho phép | Từ chối |
| app_started, alert_read, client_error | Cho phép theo allowlist | Cho phép theo allowlist | Từ chối |
| scan_started, scan_completed, scan_failed | Cho phép | Từ chối | Từ chối |

Căn cứ: [backend/iam-scanner/authorization.py, dòng 6](../../backend/iam-scanner/authorization.py#L6), [backend/iam-scanner/authorization.py, dòng 111](../../backend/iam-scanner/authorization.py#L111), [backend/cw-ingestion/lambda_function.py, dòng 37](../../backend/cw-ingestion/lambda_function.py#L37), [lib/models/cloudguard_role.dart, dòng 10](../../lib/models/cloudguard_role.dart#L10).

## 4. Kiểm kê IAM và 5. scan rủi ro

```mermaid
sequenceDiagram
  actor Admin
  participant UI as CloudGuard
  participant API as API Gateway
  participant L as IAM Scanner Lambda
  participant IAM as AWS IAM
  participant Risk as RiskAnalyzer
  participant DB as DynamoDB
  Admin->>UI: Chọn IAM hoặc bấm Bắt đầu phân tích
  UI->>API: POST /scanner action=inventory hoặc scan
  API->>L: JWT-verified event v2
  L->>IAM: Liệt kê Users, Roles, Groups, Policies
  IAM-->>L: Inventory thực
  opt action=scan
    L->>Risk: analyze(inventory)
    Risk-->>L: findings, score, coverage, errors, status
    L->>DB: PutItem scan record
    DB-->>L: saved / error
  end
  L-->>UI: JSON response
  UI-->>Admin: Hiển thị dữ liệu Backend và trạng thái
```

Inventory phân loại role theo Path thành SERVICE_LINKED, AWS_SYSTEM hoặc STANDARD. Giao diện lọc Users/Roles/Groups/Policies; scan chỉ đi từ thao tác Admin và không tự chạy khi Dashboard mở. Client gửi scan_started trước thao tác; scan_completed chỉ sau khi API xác nhận kết quả mới đã lưu; scan_failed khi request lỗi hoặc chưa xác nhận lưu. Telemetry không chặn chờ trong luồng scan.

## 6. Tính Security Score

RiskAnalyzer đếm findings theo severity rồi trừ tổng penalty khỏi 100, chặn điểm thấp nhất ở 0. RISK_WEIGHTS: CRITICAL 25, HIGH 15, MEDIUM 8, LOW 3. Nếu analyzer có lỗi, scan_status là PARTIAL; Lambda chuyển security_score thành null để tránh diễn giải một phần như điểm đầy đủ.

Ví dụ độc lập để trình bày phép tính: một CRITICAL và một MEDIUM cho 100 - 25 - 8 = 67. Đây là ví dụ toán học khớp cách tính; không khẳng định composition findings trong bản scan thực tế 67 của người dùng vì chưa có severity_counts kèm bằng chứng.

## 7. Lưu vào DynamoDB

Mỗi scan tạo scan_id UUID; scan_key ghép timestamp và scan_id để sort theo thời gian. Scanner lưu kết quả bằng PutItem với điều kiện khóa chưa tồn tại. Response chỉ có storage.saved=true sau ghi thành công; lỗi ghi trả HTTP 500. Không gửi yêu cầu write từ Flutter.

## 8–9. Lịch sử và chi tiết

History action query theo account_id, mới nhất trước, giới hạn 1–100 và tiếp tục bằng next_cursor Backend trả. Danh sách tóm tắt; Flutter dùng scan_key mở action detail để tải findings, coverage, errors. scan_id là ID nghiệp vụ, không thay scan_key làm khóa truy vấn.

```mermaid
sequenceDiagram
  actor U as Admin hoặc Auditor
  participant UI as Flutter Store
  participant API as Scanner API
  participant L as IAM Scanner Lambda
  participant DB as DynamoDB
  U->>UI: Mở History / bấm Tải thêm
  UI->>API: action=history, limit, cursor nếu có
  API->>L: POST đã xác thực
  L->>DB: Query account_id, sort mới nhất, cursor
  DB-->>L: Items và continuation
  L-->>UI: items, count, has_more, next_cursor
  U->>UI: Chọn bản ghi
  UI->>API: action=detail, scan_key
  L->>DB: Lấy detail
  DB-->>UI: Bản ghi findings/coverage/errors
```

## 10. Telemetry và 11. Dashboard/Alarm

```mermaid
sequenceDiagram
  participant App as CloudGuard
  participant API as API Gateway
  participant Ingest as CW-Ingestion Lambda
  participant Logs as CloudWatch Logs
  participant CW as CloudWatch Metrics
  participant Alarm as Dashboard / Alarm
  App->>API: POST /events + Access Token + metadata giới hạn
  API->>Ingest: HTTP API v2 event và claims
  Ingest->>Ingest: Validate event, role, status, timestamp, allowlist
  Ingest->>Logs: Ghi structured JSON
  opt eventName=scan_failed
    Ingest->>CW: ScanFailedCount=1, Unit Count, no Dimensions
  end
  Ingest-->>API: JSON success/error và HTTP status
  CW-->>Alarm: Metric datapoints cho graph/alarm
```

Lambda Ingestion hiện chỉ tạo custom metric cho scan_failed. Dashboard/Alarm biểu diễn metric/log theo cấu hình AWS được ghi trong tài liệu người dùng; danh sách widgets, alarm threshold, period và notification action không được xác minh trong source. CloudGuard Alerts trên Android không phải màn hình CloudWatch Alarm: nó hiển thị findings từ kết quả latest/detail.

## Căn cứ chính

[lib/main.dart, dòng 76](../../lib/main.dart#L76), [lib/main.dart, dòng 487](../../lib/main.dart#L487), [lib/state/cloudguard_store.dart, dòng 116](../../lib/state/cloudguard_store.dart#L116), [backend/iam-scanner/iam_inventory.py, dòng 17](../../backend/iam-scanner/iam_inventory.py#L17), [backend/iam-scanner/risk_analyzer.py, dòng 541](../../backend/iam-scanner/risk_analyzer.py#L541), [backend/iam-scanner/scan_repository.py, dòng 65](../../backend/iam-scanner/scan_repository.py#L65), [backend/cw-ingestion/lambda_function.py, dòng 455](../../backend/cw-ingestion/lambda_function.py#L455).


