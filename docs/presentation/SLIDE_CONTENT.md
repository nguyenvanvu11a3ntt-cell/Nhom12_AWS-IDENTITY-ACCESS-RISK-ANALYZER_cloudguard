# Nội dung chính thức của bộ slide CloudGuard (đúng 10 slide)

> Không thêm slide phụ lục. Mỗi slide 3–5 gạch đầu dòng; lời nói nằm riêng trong speaker notes.

## Slide 01 – Giới thiệu đề tài CloudGuard
**Mục tiêu:** Giới thiệu đề tài và ứng dụng.  
**Ý chính:** AWS Identity & Access Risk Analyzer; CloudGuard là ứng dụng Flutter Android; kiểm kê và đánh giá rủi ro IAM trên AWS.  
**Lời thuyết trình:** “CloudGuard kết nối ứng dụng di động với Backend AWS để kiểm kê một số tài nguyên IAM, phân tích theo rule và lưu kết quả. Ứng dụng hỗ trợ ưu tiên rà soát, không tự sửa IAM.”  
**Hình:** Logo/app login hoặc dashboard; không đưa thông tin đăng nhập.  
**Nguồn:** [README](../../README.md#L1); [main.dart](../../lib/main.dart#L27).

## Slide 02 – Đặt vấn đề và mục tiêu
**Mục tiêu:** Nêu nhu cầu và giới hạn.  
**Ý chính:** IAM gồm nhiều users, roles, groups, policies; rà soát thủ công khó lặp lại/khó giữ lịch sử; tự động hóa inventory và bộ rule; chuyên gia xác minh theo ngữ cảnh.  
**Lời thuyết trình:** “CloudGuard chuẩn hóa thu thập, kiểm tra và lưu lịch sử trong một phạm vi xác định. Nó không thay đánh giá chuyên gia hoặc bao phủ mọi quyền IAM.”  
**Hình:** Sơ đồ minh họa rà soát → inventory → findings → history; ghi nhãn minh họa.  
**Nguồn:** [iam_inventory.py](../../backend/iam-scanner/iam_inventory.py#L17); [risk_analyzer.py](../../backend/iam-scanner/risk_analyzer.py#L37).

## Slide 03 – Tổng quan chức năng hệ thống
**Mục tiêu:** Giới thiệu trải nghiệm và quyền.  
**Ý chính:** Cognito đăng ký/xác minh/đăng nhập/refresh/logout; Admin inventory/scan; Auditor chỉ đọc; Dashboard, Alerts, History, Detail; Telemetry app/scan/alert/client.  
**Lời thuyết trình:** “Dashboard đọc lần quét mới nhất và không tự chạy scan. Alerts trong app hiển thị findings từ scan, không phải CloudWatch Alarm. Nhóm khác không được vào Scanner.”  
**Hình:** Emulator Dashboard, Analyzer hoặc History; làm mờ định danh.  
**Nguồn:** [main.dart](../../lib/main.dart#L469); [role model](../../lib/models/cloudguard_role.dart#L10); [store](../../lib/state/cloudguard_store.dart#L116).

## Slide 04 – Công nghệ Android và Backend
**Mục tiêu:** Trình bày stack được dùng thật.  
**Ý chính:** Flutter 3.50.1/Dart 3.14.0 theo biên bản; Kotlin MainActivity và Gradle Kotlin DSL, JVM 17; material_ui/http được import; Python Lambda dùng Boto3, version runtime chưa pin trong repo.  
**Lời thuyết trình:** “Cognito được gọi bằng HTTP trực tiếp. flutter_appauth và cupertino_icons được khai báo nhưng không thấy sử dụng trong luồng Dart hiện hành. Boto3 là SDK, không phải dịch vụ AWS.”  
**Hình:** pubspec.yaml/pubspec.lock, Android config hoặc sơ đồ UI-service-API.  
**Nguồn:** [TECHNOLOGY_STACK.md](TECHNOLOGY_STACK.md); [pubspec](../../pubspec.yaml#L19); [Scanner API](../../lib/services/scanner_api_service.dart#L1).

## Slide 05 – Kiến trúc Android kết nối AWS
**Mục tiêu:** Phân biệt trách nhiệm các thành phần.  
**Ý chính:** App nhận token Cognito; API Gateway nhận Scanner/Telemetry; Scanner Lambda gọi IAM và DynamoDB; Ingestion Lambda ghi Logs/Metric; app không có AWS key hay truy cập IAM/DB trực tiếp.  
**Lời thuyết trình:** “Hai Lambda tách xử lý nghiệp vụ IAM/history khỏi telemetry. Access Token bảo vệ request; Lambda dùng quyền server-side.”  
**Hình:** Sơ đồ tổng thể tại [SYSTEM_ARCHITECTURE.md](SYSTEM_ARCHITECTURE.md#1-kiến-trúc-tổng-thể).  
**Nguồn:** [README](../../README.md#L5); [Scanner](../../backend/iam-scanner/lambda_function.py#L398); [Ingestion](../../backend/cw-ingestion/lambda_function.py#L455).

## Slide 06 – Xác thực và phân quyền
**Mục tiêu:** Giải thích Cognito, JWT, API Gateway và RBAC.  
**Ý chính:** Cognito cấp Access Token; API Gateway JWT Authorizer kiểm request theo cấu hình; Lambda kiểm token_use/sub/groups; Admin inventory/scan/read; Auditor read-only; nhóm khác bị chặn.  
**Lời thuyết trình:** “Flutter đọc group claim để dựng UI nhưng không xác minh chữ ký. API Gateway và Lambda quyết định quyền cuối. Admin được ưu tiên nếu có cả hai group.”  
**Hình:** Sequence login cùng ảnh Cognito Groups/API routes; che user/token.  
**Nguồn:** [Cognito auth](../../lib/services/cognito_auth_service.dart#L39); [authorization](../../backend/iam-scanner/authorization.py#L63); [authorize](../../backend/iam-scanner/authorization.py#L111).

## Slide 07 – Kiểm kê và phân tích rủi ro IAM
**Mục tiêu:** Giải thích scanner, rules và score.  
**Ý chính:** Boto3 kiểm kê Users/Roles/Groups/Policies; R01–R10 gồm MFA, key cũ/ít dùng, AdminAccess, wildcard, trust wildcard, policy chưa dùng, password policy, root MFA; penalty 25/15/8/3; score max(0, 100−penalty); PARTIAL score null.  
**Lời thuyết trình:** “67 là CloudGuard heuristic, không phải AWS Security Score. 1 Critical + 1 Medium cho ví dụ 67; chưa có JSON scan độc lập để xác nhận severity breakdown của snapshot thật.”  
**Hình:** Pipeline inventory → rules → findings/score và ảnh Analyzer/Coverage.  
**Nguồn:** [inventory](../../backend/iam-scanner/iam_inventory.py#L17); [weights](../../backend/iam-scanner/risk_analyzer.py#L9); [R01](../../backend/iam-scanner/risk_analyzer.py#L86).

## Slide 08 – Lưu trữ và giám sát
**Mục tiêu:** Phân biệt persistence và telemetry.  
**Ý chính:** DynamoDB partition account_id/sort scan_key; history/latest/detail qua API; Ingestion lọc event và ghi structured logs; scan_failed phát CloudGuard/Monitoring:ScanFailedCount; metric do client báo.  
**Lời thuyết trình:** “Scan mới chỉ xác nhận lưu khi Backend trả storage.saved=true. History tiếp tục bằng cursor Backend trả. App Alerts khác CloudWatch Alarm. Telemetry không có exactly-once.”  
**Hình:** DynamoDB history và CloudWatch Logs/Dashboard/Alarm; che IDs.  
**Nguồn:** [repository](../../backend/iam-scanner/scan_repository.py#L63); [events](../../backend/cw-ingestion/lambda_function.py#L28); [metric](../../backend/cw-ingestion/lambda_function.py#L430).

## Slide 09 – Demo và kết quả kiểm thử
**Mục tiêu:** Minh họa luồng và nêu đúng nguồn kết quả.  
**Ý chính:** Admin: Dashboard→IAM→một lần scan→History; Auditor xem dữ liệu; user thường bị chặn; Analyze 0 issues/Test 55/55/Debug build PASS theo báo cáo; AWS snapshot do người dùng cung cấp.  
**Lời thuyết trình:** “Thông tin đã cung cấp: 9 history items; latest ngày 16/12/2026 15:37:49; score 67, hai findings gồm một Critical và một Medium; COMPLETED. Test là local và không thay thế kiểm thử AWS thật.”  
**Hình:** App, DynamoDB/CloudWatch, kết quả test đã lưu; chú thích nguồn/ngày.  
**Nguồn:** [ACCEPTANCE_REPORT](../ACCEPTANCE_REPORT.md#L50); [layout tests](../../test/layout_stability_test.dart#L84); [DEMO_GUIDE](DEMO_GUIDE.md).

## Slide 10 – Kết luận, hạn chế và hướng phát triển
**Mục tiêu:** Tổng kết giá trị và giới hạn.  
**Ý chính:** Hoàn thành luồng Cognito/API/IAM/history/telemetry; RBAC tách quản trị và chỉ đọc; heuristic/coverage hữu hạn; không auto-remediation/full Effective Permissions; tiếp theo xác minh deployment/evidence.  
**Lời thuyết trình:** “CloudGuard minh họa quy trình phân tích một phạm vi IAM cụ thể. Findings cần được xác minh và xử lý bởi quản trị viên. Chưa tuyên bố production-ready.”  
**Hình:** Luồng định danh→kiểm kê→phân tích→lưu/giám sát và ô giới hạn.  
**Nguồn:** [SYSTEM_ARCHITECTURE](SYSTEM_ARCHITECTURE.md); [score/status](../../backend/iam-scanner/risk_analyzer.py#L579); [README](../../README.md#L74).
