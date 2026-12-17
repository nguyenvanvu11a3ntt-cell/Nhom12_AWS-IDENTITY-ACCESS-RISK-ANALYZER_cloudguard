# 01. Tổng quan đề tài CloudGuard

## Đề tài

**AWS Identity & Access Risk Analyzer – Phân tích và đánh giá rủi ro chính sách phân quyền trên AWS**. Ứng dụng di động: **CloudGuard**.

## Bài toán

AWS IAM lưu danh tính, role, group và policy phục vụ phân quyền. Khi số lượng tài nguyên tăng, việc mở từng trang IAM để kiểm tra có thể mất thời gian và khó tập hợp lịch sử kết quả. CloudGuard gom bước kiểm kê, áp dụng bộ quy tắc kiểm tra tĩnh, trình bày phát hiện theo mức độ và lưu mỗi lần quét để xem lại.

CloudGuard là công cụ hỗ trợ rà soát theo một bộ quy tắc có giới hạn. Kết quả không thay cho đánh giá chuyên gia, kiểm tra quyền hiệu lực toàn diện hoặc dịch vụ đánh giá bảo mật chính thức của AWS.

## Mục tiêu và phạm vi

- Đăng ký, xác nhận email, đăng nhập và làm mới phiên bằng Amazon Cognito.
- Gọi Scanner API có xác thực để kiểm kê IAM, yêu cầu phân tích, đọc kết quả gần nhất, lịch sử và chi tiết.
- Tính kết quả và Security Score tại Lambda Scanner; ứng dụng chỉ đọc/hiển thị dữ liệu Backend.
- Lưu lịch sử quét vào DynamoDB qua Lambda; Flutter không kết nối DynamoDB trực tiếp.
- Gửi Telemetry ứng dụng đến endpoint riêng, ghi structured logs và metric ScanFailedCount trên CloudWatch.
- Cung cấp giao diện Admin, Auditor và tài khoản chưa được cấp quyền Scanner.

Căn cứ mã nguồn: [lib/main.dart, dòng 21](../../lib/main.dart#L21), [lib/services/scanner_api_service.dart, dòng 24](../../lib/services/scanner_api_service.dart#L24), [backend/iam-scanner/lambda_function.py, dòng 151](../../backend/iam-scanner/lambda_function.py#L151), [backend/iam-scanner/scan_repository.py, dòng 63](../../backend/iam-scanner/scan_repository.py#L63).

## Đối tượng sử dụng

| Đối tượng | Quyền ứng dụng |
|---|---|
| Admin thuộc CloudGuard-Admins | Kiểm kê IAM, bắt đầu scan, xem latest/history/detail và findings |
| Auditor thuộc CloudGuard-Auditors | Xem latest/history/detail đã lưu; không inventory trực tiếp và không scan |
| Tài khoản khác | Có thể xác thực với Cognito, nhưng không được vào Scanner; giao diện chỉ hiện thông báo chưa được cấp quyền |

Nếu Access Token chứa cả hai nhóm, Admin được ưu tiên. Quyền giao diện giúp hướng dẫn người dùng; API Gateway/Lambda mới là ranh giới bảo mật có thẩm quyền.

Căn cứ: [lib/models/cloudguard_role.dart, dòng 1](../../lib/models/cloudguard_role.dart#L1), [backend/iam-scanner/authorization.py, dòng 6](../../backend/iam-scanner/authorization.py#L6), [docs/ACCEPTANCE_REPORT.md, dòng 27](../ACCEPTANCE_REPORT.md#L27).

## Chức năng đã triển khai trong source

1. Cognito SignUp, ConfirmSignUp, gửi lại mã, USER_PASSWORD_AUTH, refresh token và sign-out.
2. Dashboard đọc kết quả quét gần nhất; hiển thị điểm, trạng thái, tóm tắt inventory và severity.
3. IAM Inventory gồm Users, Roles, Groups, Policies; tìm kiếm, lọc loại và xem chi tiết.
4. Risk Analyzer cho phép Admin yêu cầu scan và xem score, findings, evidence, recommendation, coverage và lỗi.
5. Security Alerts là danh sách findings lấy từ kết quả quét gần nhất, có lọc severity và xem chi tiết.
6. Scan History đọc trang theo cursor Backend trả về; mở chi tiết theo scan_key.
7. Telemetry gồm app_started, scan_started, scan_completed, scan_failed, alert_read và client_error.
8. Trạng thái loading, empty, error, PARTIAL, mất mạng, session hết hạn và phân quyền được xử lý trong các lớp UI/service/store.

Căn cứ: [lib/screens/cognito_signup_screen.dart, dòng 49](../../lib/screens/cognito_signup_screen.dart#L49), [lib/screens/dashboard_page.dart, dòng 23](../../lib/screens/dashboard_page.dart#L23), [lib/screens/users_page.dart, dòng 48](../../lib/screens/users_page.dart#L48), [lib/screens/analyzer_page.dart, dòng 30](../../lib/screens/analyzer_page.dart#L30), [lib/screens/alerts_page.dart, dòng 22](../../lib/screens/alerts_page.dart#L22), [lib/screens/scan_history_page.dart, dòng 17](../../lib/screens/scan_history_page.dart#L17), [lib/services/cloudwatch_telemetry_service.dart, dòng 8](../../lib/services/cloudwatch_telemetry_service.dart#L8).

## Chức năng chưa triển khai hoặc không nên trình bày như đã có

- Không tính đầy đủ effective permissions của từng principal; không phân tích IAM Group policies.
- Không kiểm tra mọi dạng quyền, mọi loại policy hoặc mọi role AWS; một số role hệ thống/service-linked bị bỏ qua khi scan.
- Không tự động sửa policy, thu hồi access key, khóa user hoặc khắc phục finding.
- Không có alert triage có trạng thái đã xử lý lưu lâu dài; alert_read chỉ là telemetry thao tác xem.
- Không có giám sát liên tục hoặc lịch quét tự động trong source Flutter.
- Không có SSO/social login, MFA challenge hoàn chỉnh hoặc luồng quên mật khẩu được triển khai trong app.
- Không có giao diện trong app để gán tài khoản vào nhóm Cognito.
- Không có bằng chứng source triển khai cross-account AssumeRole; Scanner dùng credential môi trường thực thi Lambda.
- CloudWatch ScanFailedCount là metric do client báo cáo khi client nhận lỗi; nó không phải bộ dò lỗi độc lập từ AWS.

## Khác với kiểm tra IAM thủ công

CloudGuard đưa inventory, bộ quy tắc, score và lịch sử về một luồng di động; giúp lặp lại cùng một nhóm kiểm tra và so sánh các bản ghi. Kiểm tra thủ công vẫn cần khi xác thực bối cảnh, xem policy đầy đủ trong AWS, đánh giá quan hệ quyền hiệu lực hoặc quyết định khắc phục. CloudGuard không thay thế quy trình phê duyệt thay đổi IAM.

## Lưu ý về code còn sót từ giao diện cũ

Trong source vẫn có risk_models.dart, common_widgets.dart và risk_donut_chart.dart chứa model/widget theo kiểu demo cũ. Tìm kiếm import/reference trong lib không thấy chúng được MainScreen hoặc các page đang dùng gọi đến. Không đưa các model cũ này vào sơ đồ luồng runtime. Đây là nhận xét về đồ thị import hiện tại, không phải kết luận đã xóa chúng khỏi project.

Căn cứ: [lib/main.dart, dòng 6](../../lib/main.dart#L6), [lib/models/risk_models.dart, dòng 18](../../lib/models/risk_models.dart#L18), [lib/widgets/common_widgets.dart, dòng 1](../../lib/widgets/common_widgets.dart#L1), [lib/widgets/risk_donut_chart.dart, dòng 4](../../lib/widgets/risk_donut_chart.dart#L4).

## Mức độ xác minh

Phân tích chức năng trên dựa trên source hiện có. Kết quả AWS thực tế được cung cấp trước đó được tổng hợp riêng tại [10. Kết quả kiểm thử](10_TEST_RESULTS.md); không có truy vấn AWS nào được thực hiện trong Giai đoạn 16.
