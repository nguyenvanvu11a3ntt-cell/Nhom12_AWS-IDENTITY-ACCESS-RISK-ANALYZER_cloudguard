# 08. Kịch bản demo CloudGuard (5–7 phút)

## Chuẩn bị

- Cài APK đã xác nhận đúng nguồn build; metadata APK hiện trong workspace sai khác báo cáo build cũ, xem 10_TEST_RESULTS.md.
- Thiết bị có Internet; chuẩn bị sẵn Cognito Admin và Auditor đã được gán group. Không ghi thông tin đăng nhập vào slide.
- Đăng nhập thử trước buổi demo; mở CloudWatch Console sẵn ở region ap-southeast-2.
- Che email, sub, token, password, account ID, ARN, log có định danh.
- Chỉ chạy một scan thật có chủ đích vì thao tác này có thể tạo thêm record DynamoDB. Không bấm scan liên tục/không cố tình tạo lỗi.
- Nếu API/mạng gặp lỗi, dùng ảnh đã chụp và trình bày đúng trạng thái; không thay bằng dữ liệu giả.

## Timeline khoảng 6 phút

| Thời gian | Thao tác | Nội dung cần giải thích |
|---|---|---|
| 0:00–0:30 | Giới thiệu app và sơ đồ | Cognito xác thực; API Gateway bảo vệ; Scanner xử lý IAM/history; Ingestion ghi telemetry. |
| 0:30–1:00 | Đăng nhập Admin đã chuẩn bị | Access Token gửi đến API; Backend kiểm nhóm. Không để lộ password. |
| 1:00–1:40 | Dashboard | Đọc latest; score/findings/status từ Backend; Dashboard không tự scan. |
| 1:40–2:20 | IAM Inventory | Chuyển Users/Roles/Groups/Policies; tìm một item, mở detail. |
| 2:20–3:30 | Analyzer, nhấn scan một lần | Lambda đọc inventory, áp rules, lưu DynamoDB. Không có progress giả. |
| 3:30–4:10 | Xem kết quả và Coverage | Giải thích status, score, finding evidence/recommendation, giới hạn Groups/roles. |
| 4:10–4:50 | History → detail | Bản ghi mới, phân trang cursor, detail dùng scan_key. |
| 4:50–5:40 | Logout → login Auditor | Xem latest/history; chỉ ra không có inventory hoặc scan quyền Admin. |
| 5:40–6:20 | CloudWatch Dashboard/Logs/Alarm | Chỉ ra telemetry/metric đã có. ScanFailedCount là client-reported. Không phát lỗi để đổi alarm. |
| 6:20–6:40 | Kết luận | 10 rule heuristic; chưa full effective permissions; không remediation; nhắc bằng chứng và giới hạn. |

Rút còn 5 phút bằng cách chỉ xem một loại Inventory và dùng screenshot cho Auditor/CloudWatch. Kéo đến 7 phút bằng cách giải thích một finding và coverage.

## Lời dẫn ngắn

“CloudGuard xác thực người dùng bằng Cognito. Admin có thể xem inventory IAM và chủ động chạy scan. Scanner Lambda dùng quyền runtime để đọc IAM, áp dụng rules, lưu kết quả vào DynamoDB rồi trả findings về điện thoại. Auditor chỉ xem kết quả đã lưu. Sự kiện ứng dụng đi qua endpoint Telemetry riêng đến CloudWatch; ScanFailedCount chỉ đếm lỗi scan mà client báo. Điểm số là heuristic của đồ án; coverage chưa bao gồm IAM Groups và toàn bộ effective permissions.”

## Quy tắc demo

Không đưa token/password/email/mã xác nhận lên máy chiếu. Không phát sinh scan_failed/alert_resolved giả. Không tạo nhiều record chỉ để làm biểu đồ. Không gọi Dashboard findings là Alarm real-time. Nếu thiết bị lỗi, mô tả đúng và chuyển ảnh minh chứng đã ghi ngày.
