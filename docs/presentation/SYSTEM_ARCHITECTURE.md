# Kiến trúc hệ thống CloudGuard

## Độ tin cậy của mô tả

Sơ đồ dựa trên source Flutter/Python, README và nghiệm thu. AWS không được truy vấn trong lượt tài liệu. JWT authorizer, cấu hình Lambda, Console và Alarm được mô tả theo tài liệu/bằng chứng người dùng, không xác nhận trạng thái live hiện tại.

## 1. Kiến trúc tổng thể

```mermaid
flowchart LR
  User[Người dùng] --> App[CloudGuard Android Flutter]
  App -->|Sign-up, sign-in, refresh| Cognito[Amazon Cognito User Pool]
  App -->|Access Token, POST scanner| API[API Gateway HTTP API]
  App -->|Access Token, POST events| API
  API --> Scanner[Lambda IAM Scanner]
  API --> Ingest[Lambda CW Ingestion]
  Scanner -->|Boto3 read calls| IAM[AWS IAM]
  Scanner -->|PutItem, Query, GetItem| DDB[(DynamoDB Scan History)]
  Ingest -->|Structured JSON| Logs[CloudWatch Logs]
  Ingest -->|scan_failed only| Metric[CloudWatch ScanFailedCount]
  Metric --> Monitor[CloudWatch Dashboard / Alarm]
```

## 2. Luồng đăng nhập và xác thực

```mermaid
sequenceDiagram
  actor U as Người dùng
  participant App as CloudGuard
  participant C as Cognito User Pool API
  participant GW as API Gateway JWT Authorizer
  participant L as Scanner Lambda
  U->>App: Nhập thông tin đăng nhập
  App->>C: InitiateAuth USER_PASSWORD_AUTH
  C-->>App: Access, ID, Refresh Token
  App->>App: Giữ token trong RAM; đọc group claim cho UI
  App->>GW: POST scanner + Bearer Access Token
  GW->>GW: JWT verification theo authorizer config
  GW->>L: HTTP API event + claims
  L->>L: Kiểm token_use, sub, groups, action
  L-->>App: JSON response / HTTP status
```

Đăng ký/confirm/resend dùng Cognito API; refresh dùng REFRESH_TOKEN_AUTH. API issuer/audience config live chưa kiểm tra trong lượt này.

## 3. Luồng kiểm kê và phân tích IAM

```mermaid
sequenceDiagram
  actor Admin
  participant App as Flutter UI / Store
  participant GW as API Gateway
  participant L as IAM Scanner Lambda
  participant IAM as AWS IAM
  participant R as RiskAnalyzer
  Admin->>App: Mở IAM hoặc nhấn scan
  App->>GW: POST /scanner action inventory hoặc scan
  GW->>L: Request đã qua authorizer
  L->>L: Kiểm tra identity và RBAC
  L->>IAM: Boto3 list/get IAM operations
  IAM-->>L: Inventory và metadata
  opt action scan
    L->>R: analyze(inventory)
    R-->>L: findings, severity, score, coverage, errors
  end
  L-->>App: JSON theo action
  App-->>Admin: Inventory hoặc kết quả thực
```

Inventory trả summary/resource arrays. Scan chỉ được Admin khởi tạo; Dashboard không tự scan. Flutter không tính lại score.

## 4. Lưu và truy xuất DynamoDB

```mermaid
sequenceDiagram
  participant App as Flutter Store
  participant API as Scanner API
  participant L as Scanner Lambda
  participant Repo as ScanRepository
  participant DB as DynamoDB
  App->>API: action scan
  API->>L: Request + verified claims
  L->>Repo: Persist scan record
  Repo->>DB: PutItem account_id, scan_key
  DB-->>Repo: Success/error
  Repo-->>L: saved state
  L-->>App: Result + storage.saved
  App->>API: latest/history/detail
  API->>L: Read action
  L->>Repo: Query/GetItem
  Repo->>DB: Read by account_id / scan_key
  DB-->>App: Records via Lambda/API
```

Table được tài liệu gọi là CloudGuard-Scan-History, partition key account_id, sort key scan_key. History phân trang bằng next_cursor từ Backend; detail dùng scan_key. Flutter chỉ báo scan mới đã lưu khi storage.saved=true. App không truy cập DynamoDB trực tiếp.

## 5. Telemetry và CloudWatch

```mermaid
sequenceDiagram
  participant App as Flutter telemetry queue
  participant API as API Gateway
  participant L as CW Ingestion
  participant Logs as CloudWatch Logs
  participant M as CloudWatch Metrics
  participant View as Dashboard / Alarm
  App->>API: POST events + Access Token + metadata
  API->>L: JWT claims + HTTP API event
  L->>L: Role, event allowlist, schema, metadata checks
  L->>Logs: Structured JSON log
  opt scan_failed
    L->>M: ScanFailedCount=1 Count
  end
  L-->>App: JSON response/status
  Logs-->>View: Log widgets/query nếu cấu hình
  M-->>View: Graph/alarm evaluation
```

Event hỗ trợ: app_started, scan_started, scan_completed, scan_failed, alert_read, client_error. Ingestion chuẩn hóa scan_failed/client_error thành status error; event khác success. Chỉ scan_failed phát metric CloudGuard/Monitoring:ScanFailedCount, không Dimensions. Đây là client-reported metric. Không có alert_resolved.

## 6. Luồng nội bộ Android

```mermaid
flowchart TB
  Main[main.dart: app, navigation, global error handler]
  Screens[Dashboard / IAM / Analyzer / Alerts / History]
  Store[CloudGuardStore ChangeNotifier]
  Auth[Cognito auth + registration services]
  Scanner[ScannerApiService]
  Telemetry[CloudWatchTelemetryService]
  Error[FlutterErrorMonitor]
  Models[JSON models and parsers]
  C[Cognito API]
  GW[API Gateway]

  Main --> Screens
  Screens --> Store
  Main --> Auth
  Store --> Scanner
  Store --> Telemetry
  Auth --> C
  Scanner --> Models
  Scanner --> GW
  Telemetry --> GW
  Main --> Error
  Error --> Telemetry
```

UI dùng NavigationBar/IndexedStack; screen quan sát store qua AnimatedBuilder. Store giữ state theo session và loại response của phiên cũ khi session đổi/logout.

## 7. Ma trận RBAC

| Action | Admin | Auditor | Nhóm khác/không có nhóm |
|---|---:|---:|---:|
| inventory, scan | Cho phép | Từ chối | Từ chối |
| latest, history, detail | Cho phép | Cho phép | Từ chối |
| Telemetry | Theo allowlist; scan events admin-only | Chỉ event được phép | Từ chối |

Flutter role gating chỉ điều chỉnh UI; API Gateway/Lambda là nguồn quyết định quyền cuối. Nếu claims chứa cả hai nhóm, Admin được ưu tiên.

## 8. Sáu dịch vụ AWS

| Dịch vụ | Vai trò; input → output | Bảo mật và liên kết | Bằng chứng/giới hạn |
|---|---|---|---|
| Cognito User Pools | SignUp/confirm/sign-in/refresh → token, claims | Public app client; Access Token đi API; không nhúng AWS key | Region ap-southeast-2 và flow trong [auth source](../../lib/services/cognito_auth_service.dart#L39). User Pool live/group settings chưa kiểm tra. |
| API Gateway HTTP API | Nhận POST /scanner và /events → response HTTP/JSON | Bearer Access Token; authorizer chuyển claims đến Lambda | Paths trong [Scanner service](../../lib/services/scanner_api_service.dart#L25), [Telemetry](../../lib/services/cloudwatch_telemetry_service.dart#L40). Authorizer config live chưa có IaC. |
| Lambda | Scanner và Ingestion xử lý hai luồng riêng | Server-side role; kiểm claims; không chia secret với app | [Scanner handler](../../backend/iam-scanner/lambda_function.py#L398), [Ingestion](../../backend/cw-ingestion/lambda_function.py#L455). Runtime/role/policy chưa được kiểm. |
| IAM | Nguồn inventory, MFA/key/policy/trust/root summary | Lambda gọi Boto3; source dùng operations đọc | [Inventory](../../backend/iam-scanner/iam_inventory.py#L17), [rules](../../backend/iam-scanner/risk_analyzer.py#L86). Least-privilege role live chưa đối chiếu. |
| DynamoDB | Lưu scan và query lịch sử | Scanner Lambda truy cập; account_id/scan_key | [Repository](../../backend/iam-scanner/scan_repository.py#L63), [README](../../backend/README.md#L77). Encryption/retention console chưa kiểm. |
| CloudWatch | Structured logs, metric, dashboard/alarm | Ingestion lọc metadata; metric chỉ cho scan_failed | [Metric code](../../backend/cw-ingestion/lambda_function.py#L430). Dashboard/alarm names được báo trong tài liệu; trạng thái/action live chưa xác minh. |

## 9. Vai trò các file Backend

- authorization.py: identity/claims/group và action authorization. [Dòng 63](../../backend/iam-scanner/authorization.py#L63)
- iam_inventory.py: phân trang IAM list; map Users/Roles/Groups/Policies; phân loại roles theo path. [Dòng 17](../../backend/iam-scanner/iam_inventory.py#L17)
- lambda_function.py: parse API Gateway v2/body, dispatch inventory/scan/latest/history/detail, response/errors. [Dòng 81](../../backend/iam-scanner/lambda_function.py#L81)
- risk_analyzer.py: 10 rule, score, coverage/status. [Dòng 37](../../backend/iam-scanner/risk_analyzer.py#L37)
- scan_repository.py: serialization, PutItem, Query/GetItem history. [Dòng 63](../../backend/iam-scanner/scan_repository.py#L63)
- cw-ingestion/lambda_function.py: claim/RBAC, validate event, sanitize metadata, structured logs, metric. [Dòng 243](../../backend/cw-ingestion/lambda_function.py#L243)
- cognito-pre-signup/lambda_function.py: source riêng kiểm email trùng; không đồng nhất với telemetry Ingestion. Trigger live chưa xác nhận. [Dòng 13](../../backend/cognito-pre-signup/lambda_function.py#L13)

## 10. Các rule và giới hạn

| Rule | Điều kiện | Severity | Giới hạn |
|---|---|---|---|
| R01 | IAM user có password/login profile nhưng thiếu MFA | HIGH | Không tính các external identity |
| R02 | Active access key lớn hơn 90 ngày | HIGH | Ngưỡng do CloudGuard định nghĩa |
| R03 | Active key không dùng >90 ngày; thiếu last-used dùng tuổi key | MEDIUM | Last-used không phản ánh hết bối cảnh |
| R04 | Role gắn AWS AdministratorAccess | HIGH | Không tính mọi effective permission |
| R05 | Allow có Action=* và Resource=* | CRITICAL; HIGH khi có Condition | Heuristic, không thay IAM policy evaluation |
| R06 | Allow Action kết thúc :* | MEDIUM | Không đầy đủ SCP/boundary/condition |
| R07 | Allow trust policy có wildcard principal | HIGH; MEDIUM khi có Condition | Không mô phỏng toàn trust chain |
| R08 | Customer-managed policy không attach và không làm boundary | LOW | Không tự xóa |
| R09 | Password policy vắng hoặc min length <14 hoặc reuse prevention <24 | MEDIUM | Chỉ xét ngưỡng source |
| R10 | Account summary báo root MFA tắt | CRITICAL | Phụ thuộc IAM account summary |

Căn cứ: [R01](../../backend/iam-scanner/risk_analyzer.py#L86), [R02–R03](../../backend/iam-scanner/risk_analyzer.py#L131), [R04](../../backend/iam-scanner/risk_analyzer.py#L205), [R05–R06](../../backend/iam-scanner/risk_analyzer.py#L278), [R07](../../backend/iam-scanner/risk_analyzer.py#L377), [R08](../../backend/iam-scanner/risk_analyzer.py#L422), [R09](../../backend/iam-scanner/risk_analyzer.py#L454), [R10](../../backend/iam-scanner/risk_analyzer.py#L504). Weights và aggregation: [risk_analyzer.py](../../backend/iam-scanner/risk_analyzer.py#L9), [score/status](../../backend/iam-scanner/risk_analyzer.py#L579).

Score = max(0, 100 − 25×Critical − 15×High − 8×Medium − 3×Low). 1 Critical + 1 Medium = 67. Type CLOUDGUARD_HEURISTIC; không phải AWS score. Lỗi một phần → PARTIAL, score null. Coverage chưa xét group policies; chỉ phân tích STANDARD role, service-linked/AWS-system roles được bỏ qua; không tính đầy đủ permissions từ SCP, boundaries, session policies và trust chain.
