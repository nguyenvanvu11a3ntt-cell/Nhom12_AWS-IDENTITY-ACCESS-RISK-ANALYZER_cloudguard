# Báo cáo tổng hợp CloudGuard

> Báo cáo phục vụ thuyết trình. Bộ trình chiếu chính thức giới hạn đúng 10 slide tại [SLIDE_CONTENT.md](SLIDE_CONTENT.md). Thông tin chưa xác minh trên AWS Console được phân biệt theo nguồn.

## Đề tài và phạm vi

**AWS Identity & Access Risk Analyzer** là ứng dụng Flutter Android CloudGuard. Ứng dụng xác thực qua Cognito, gọi Backend để kiểm kê một số tài nguyên IAM, chạy bộ quy tắc rủi ro, lưu kết quả để xem lại và gửi telemetry. Không đưa AWS Access Key vào Android.

Đối tượng: Admin có quyền inventory/scan/đọc; Auditor chỉ đọc kết quả; tài khoản không thuộc hai nhóm bị chặn Scanner. Chức năng có source gồm đăng ký/xác minh/đăng nhập/refresh/logout; Inventory Users/Roles/Groups/Policies; scan/findings/score/coverage; latest/history/detail; app Alerts từ findings; Telemetry cho app/scan/alert/client error.

Không có chức năng tự sửa IAM, không phân tích đầy đủ Effective Permissions, không phân tích IAM Group policies và không có bằng chứng gửi notification bên ngoài cho Alarm.

## Kiến trúc

Flutter nhận token từ Cognito, gọi API Gateway với Access Token qua POST /scanner và POST /events. API Gateway định tuyến đến Scanner Lambda hoặc CW Ingestion Lambda. Scanner gọi IAM qua Boto3, phân tích kết quả, ghi/đọc DynamoDB. Ingestion lọc telemetry, ghi structured logs và chỉ phát ScanFailedCount khi event là scan_failed. App không truy cập IAM/DynamoDB trực tiếp.

Các luồng, sáu Mermaid và bảng sáu dịch vụ AWS nằm tại [SYSTEM_ARCHITECTURE.md](SYSTEM_ARCHITECTURE.md). Công nghệ Android/Python và các dependency thật sự dùng nằm tại [TECHNOLOGY_STACK.md](TECHNOLOGY_STACK.md).

## Rủi ro và điểm số

Có 10 rule: user có password thiếu MFA; access key cũ hoặc ít dùng; role gắn AdministratorAccess; wildcard toàn quyền hoặc theo service; wildcard trust principal; customer-managed policy không dùng; password policy yếu/thiếu; root MFA tắt. Bảng điều kiện/severity/giới hạn và căn cứ source ở [SYSTEM_ARCHITECTURE.md](SYSTEM_ARCHITECTURE.md#10-các-rule-rủi-ro-và-giới-hạn).

Penalty: CRITICAL=25, HIGH=15, MEDIUM=8, LOW=3. Công thức: max(0, 100 − tổng penalty). Ví dụ 1 Critical + 1 Medium: 100−25−8=67. Đây là CloudGuard heuristic, không phải điểm AWS. PARTIAL có thể trả score null.

## Kết quả và nguồn bằng chứng

| Hạng mục | Kết quả | Nguồn/giới hạn |
|---|---|---|
| Analyze | 0 issues | Ghi trong nghiệm thu trước; lượt này không chạy lại |
| Test | 55/55 PASS | Ghi trong nghiệm thu; test cục bộ, HTTP mock |
| Debug APK | PASS theo báo cáo trước | Không build lại; metadata APK hiện có từng không khớp hash/kích thước báo cáo |
| Backend sync | 6 file; archive/hash/AST PASS | Theo backend README/biên bản; không chứng minh source AWS live giống hệt |
| 9 history records; latest 16/12/2026 15:37:49; score 67; 2 findings (1 Critical, 1 Medium); COMPLETED | Người dùng cung cấp | Chưa đối chiếu AWS trực tiếp lượt này |
| Admin/Auditor/tài khoản thường UI đã được thử | Người dùng cung cấp/biên bản trước | Không thử lại ở lượt này |
| AWS live hiện thời | Chưa xác minh độc lập | Không gọi AWS/API theo phạm vi |

Chi tiết demo/ảnh ở [DEMO_GUIDE.md](DEMO_GUIDE.md) và [SCREENSHOT_CHECKLIST.md](SCREENSHOT_CHECKLIST.md); câu hỏi phản biện ở [DEFENSE_QA.md](DEFENSE_QA.md).

## Giới hạn cần trình bày

- Heuristic không thay policy evaluation; không bao quát đủ SCP, permission boundary, session policies, toàn bộ trust chain và điều kiện runtime.
- Groups chưa được phân tích; coverage báo groups_analyzed=false. Chỉ STANDARD roles được phân tích; loại role khác bị bỏ qua.
- ScanFailedCount là metric do client báo. Dashboard có thể chứa dữ liệu test; Alarm action hiện thời chưa kiểm tra.
- Lambda runtime/execution role/environment, JWT authorizer settings và Cognito Pre-SignUp trigger đang gắn live chưa xác minh ở lượt này.
- Token chỉ giữ trong RAM theo source; chưa có persistent secure storage.
- Không tự sửa IAM; không tuyên bố production-ready.

## Nguồn tài liệu

[README dự án](../../README.md), [README Backend](../../backend/README.md), [Báo cáo nghiệm thu](../ACCEPTANCE_REPORT.md), [pubspec.yaml](../../pubspec.yaml), [pubspec.lock](../../pubspec.lock), mã nguồn lib/, backend/ và test/.
