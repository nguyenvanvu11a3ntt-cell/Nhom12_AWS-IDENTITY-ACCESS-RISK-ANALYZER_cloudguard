# 06. Kiến trúc bảo mật

## Danh tính và JWT

Cognito tạo Access Token sau USER_PASSWORD_AUTH. Flutter gửi token này trong header Authorization: Bearer khi gọi Scanner/Events; không gửi ID Token thay thế. Token có claim token_use và cognito:groups. Client giải mã JWT payload không đồng nghĩa xác minh chữ ký; mã nguồn ghi rõ việc đọc claim phía client chỉ để điều chỉnh giao diện. API Gateway JWT Authorizer được nêu trong kiến trúc hiện tại; Lambda kiểm tra lại các claim được HTTP API đưa vào requestContext.

## RBAC hai lớp

1. **Giao diện:** nhóm Admin/Auditor/none quyết định tab, nút và `app_started`/`client_error`.
2. **Backend:** Scanner Lambda kiểm tra token_use=access, sub và nhóm rồi áp allowlist action. Ingestion Lambda kiểm tra Access Token/group và giới hạn event theo role. Request body không nhận role do app tự khai.

Admin được ưu tiên khi có cả hai group. Tài khoản thường có thể đăng nhập nhưng không thể gọi Scanner. Việc ẩn nút chỉ là UX, không phải security boundary.

Căn cứ: [lib/services/cognito_auth_service.dart, dòng 48](../../lib/services/cognito_auth_service.dart#L48), [backend/iam-scanner/authorization.py, dòng 63](../../backend/iam-scanner/authorization.py#L63), [backend/cw-ingestion/lambda_function.py, dòng 158](../../backend/cw-ingestion/lambda_function.py#L158).

## Vì sao Flutter không có AWS Access Key

Flutter gọi Cognito public User Pool API và API Gateway bằng Access Token. Quyền AWS IAM để đọc IAM, ghi DynamoDB và CloudWatch đặt phía Lambda execution role; không nhúng AWS Access Key/Secret Access Key vào APK. Token người dùng không phải AWS IAM credential. Source hiện không có assume-role cross-account; việc scan dùng credential do môi trường thực thi Lambda cung cấp.

## Quyền IAM của Lambda và least privilege

Source Scanner chỉ gọi các IAM API đọc dữ liệu, DynamoDB put/query/get và các thao tác CloudWatch Logs/PutMetricData trong Ingestion. Không thấy thao tác sửa/xóa IAM. Tuy nhiên ZIP không chứa IAM execution-role policy JSON hoặc console screenshot. Do đó có thể nói implementation không gọi API mutation trong source; không thể khẳng định execution role trên AWS đang đúng least privilege nếu chưa kiểm tra policy thực tế.

Căn cứ: [backend/iam-scanner/iam_inventory.py, dòng 7](../../backend/iam-scanner/iam_inventory.py#L7), [backend/iam-scanner/risk_analyzer.py, dòng 104](../../backend/iam-scanner/risk_analyzer.py#L104), [backend/iam-scanner/scan_repository.py, dòng 103](../../backend/iam-scanner/scan_repository.py#L103), [backend/cw-ingestion/lambda_function.py, dòng 430](../../backend/cw-ingestion/lambda_function.py#L430).

## Bảo vệ lịch sử

Flutter không kết nối DynamoDB; mọi history/latest/detail đi qua Scanner API, nơi xác thực và phân quyền action. Partition key account_id lấy từ cấu hình TARGET_ACCOUNT_ID phía Scanner repository; sort key scan_key. Source dùng consistent reads và conditional put tránh ghi đè khóa đã có. Encryption-at-rest, PITR, retention/TTL, backup và table resource policy không được chứng minh bởi Python source, nên cần xác minh trong Console nếu hội đồng hỏi.

## Telemetry và dữ liệu nhạy cảm

Flutter tạo metadata giới hạn theo event, không gửi username/password/token/email/stack trace. Client filters keys nhạy cảm thường gặp và giới hạn chuỗi. Ingestion dùng allowlist field theo event, validate kiểu/range, chuẩn hóa status theo event name, ghi structured JSON; outer exception log chỉ ghi errorType/requestId, không log raw request/token/stack. `client_error` chỉ truyền errorType; fingerprint không gửi lên AWS mà chỉ dùng cục bộ để dedup.

Cần mô tả giới hạn đúng: việc lọc metadata là defense-in-depth cho payload ứng dụng hiện tại, không phải cơ chế phân loại mọi dữ liệu tùy ý. Logs/metric có thể chứa requestId, role, tên rule/severity/scan metadata theo contract. Không đưa log thực có thông tin nhạy cảm lên slide công khai.

Căn cứ: [lib/services/cloudwatch_telemetry_service.dart, dòng 110](../../lib/services/cloudwatch_telemetry_service.dart#L110), [lib/services/cloudwatch_telemetry_service.dart, dòng 157](../../lib/services/cloudwatch_telemetry_service.dart#L157), [lib/services/flutter_error_monitor.dart, dòng 45](../../lib/services/flutter_error_monitor.dart#L45), [backend/cw-ingestion/lambda_function.py, dòng 243](../../backend/cw-ingestion/lambda_function.py#L243), [backend/cw-ingestion/lambda_function.py, dòng 577](../../backend/cw-ingestion/lambda_function.py#L577).

## Phiên đăng nhập và chống response cũ

Access/ID/Refresh Token hiện ở RAM. Khi Access Token sắp hết hạn service refresh một lần dùng chung; refresh thất bại thì xóa session và app yêu cầu đăng nhập lại. Sign-out tăng session generation; Store/Scanner/Telemetry bỏ qua response/sự kiện thuộc generation cũ và clear state khi store bị dispose. Phiên không được lưu bền qua lần khởi động app theo source hiện tại.

## Rủi ro/giới hạn bảo mật còn lại

- Không có kiểm tra AWS Console ở Giai đoạn 16 đối với API Gateway issuer/audience, Lambda role policies, resource policies, DynamoDB encryption/backup, CloudWatch retention hoặc alarm actions.
- UI đọc group claim từ JWT payload chưa xác minh chữ ký; Backend phải luôn giữ kiểm tra token và RBAC.
- App Client ID và API endpoint là cấu hình client, không phải secret; không chụp Access Token, refresh token, password, confirmation code, email, sub/ARN hoặc account ID thật lên slide.
- User tự đăng ký không tự động trở thành Admin/Auditor. Quyền group cần được cấp riêng qua quy trình quản trị.
- Source Cognito Pre-SignUp kiểm tra trùng email bằng ListUsers, nhưng trạng thái trigger đang gắn vào User Pool chưa xác minh.
- Bản Debug APK không phải bản phân phối production; hiện chưa có release signing evidence.

Căn cứ thêm: [lib/services/cognito_auth_service.dart, dòng 217](../../lib/services/cognito_auth_service.dart#L217), [lib/state/cloudguard_store.dart, dòng 51](../../lib/state/cloudguard_store.dart#L51), [docs/ACCEPTANCE_REPORT.md, dòng 78](../ACCEPTANCE_REPORT.md#L78).
