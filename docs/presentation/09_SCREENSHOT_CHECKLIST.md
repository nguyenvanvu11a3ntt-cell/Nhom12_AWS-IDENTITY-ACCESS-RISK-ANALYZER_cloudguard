# 09. Checklist ảnh minh chứng

Không có ảnh mới được chụp trong Giai đoạn 16. Đây là checklist để nhóm thu thập ảnh thật trực tiếp từ thiết bị/Console trước khi làm slide. Mọi ảnh phải che nhận dạng và credential.

| Mã | Tên file gợi ý | Đường dẫn mở màn hình | Nội dung cần có | Slide | Che thông tin |
|---|---|---|---|---:|---|
| IMG-01 | 01-cloudguard-login.png | Android Emulator → mở CloudGuard → Login | Branding và form đăng nhập | 7 | Username/password; Pool/client config nếu cần |
| IMG-02 | 02-admin-dashboard.png | App → đăng nhập Admin → Tổng quan | Latest, score, status, tóm tắt | 3, 12 | scan_id/resource names nếu không cần |
| IMG-03 | 03-iam-inventory.png | App → IAM → lần lượt Users/Roles/Groups/Policies | Summary, category tabs, nguồn Backend | 9 | Account ID, email, names, ARN |
| IMG-04 | 04-iam-resource-detail.png | App → chọn resource → detail sheet | Loại, role type, metadata | 9 | ARN, ID, resource name |
| IMG-05 | 05-analyzer-completed.png | App → Phân tích → chạy một scan có chủ đích | Status, score, findings count | 10, 12 | Resource name/ARN; ghi timestamp |
| IMG-06 | 06-finding-detail.png | App → mở finding | Rule ID, severity, description, evidence, recommendation | 11 | Evidence có identifiers |
| IMG-07 | 07-scan-coverage.png | App → Analyzer/History → Coverage | Users, standard roles, skipped roles, group scope, limitations | 11, 15 | Dữ liệu tài nguyên thật |
| IMG-08 | 08-scan-history.png | App → History | Bản ghi, status, score, thời gian | 13 | Account ID, scan IDs/keys |
| IMG-09 | 09-scan-detail.png | App → History → chọn record | Findings, coverage, status, history origin | 13 | scan_key, account_id, ARN |
| IMG-10 | 10-auditor-read-only.png | Logout → login Auditor → History/Analyzer | Kết quả đã lưu, không có quyền scan/inventory | 4, 16 | Danh tính/token |
| IMG-11 | 11-user-no-access.png | Login user không thuộc hai group | Thông báo chưa cấp quyền Scanner | 4, 16 | Email/username |
| IMG-12 | 12-cognito-groups.png | AWS Console → Cognito → User pools → pool → Groups | Nhóm Admin/Auditor | 4, 7 | Email, sub, username, account ID |
| IMG-13 | 13-api-routes-authorizer.png | Console → API Gateway → APIs → API → Routes/Authorization | POST /scanner, POST /events, authorizer nếu có | 8 | Token/header, account IDs/URLs theo yêu cầu |
| IMG-14 | 14-scanner-lambda.png | Console → Lambda → Functions → CloudGuard-IAM-Scanner | Function overview/deploy version nếu cần | 6, 10 | ARN, env secrets |
| IMG-15 | 15-iam-resources.png | Console → IAM → Dashboard/Users/Roles/Policies | Resource categories làm nguồn inventory | 9 | account ID, user names, ARN, key IDs |
| IMG-16 | 16-dynamodb-history.png | Console → DynamoDB → Tables → CloudGuard-Scan-History → Explore items | Key schema và bản ghi | 10, 13 | account_id, scan_key, findings chứa tên |
| IMG-17 | 17-cloudwatch-dashboard.png | Console → CloudWatch → Dashboards → CloudGuard-Monitoring-Dashboard | Widgets và time range | 14, 17 | Account IDs/log data; ghi dữ liệu có thể có test events |
| IMG-18 | 18-cloudwatch-logs.png | Console → CloudWatch → Logs → log group /aws/lambda/CloudGuard-CW-Ingestion | Structured event/status/time | 14 | Request ID, token/email/PII nếu có |
| IMG-19 | 19-cloudwatch-alarm.png | Console → CloudWatch → Alarms → CloudGuard-ScanFailed-Alarm | Metric, period, threshold, state | 14 | Không cố tình tạo lỗi để đổi state |
| IMG-20 | 20-flutter-tests.png | Terminal → phiên kiểm thử Flutter đã có hoặc lần kiểm thử được phép sau này | Analyze/test/build summary | 16 | Đóng terminal khác có secrets; không chỉnh output |
| IMG-21 | 21-current-apk-metadata.png | PowerShell → metadata APK | Path, size, SHA256, timestamp | 16/phụ lục | User profile path; ghi rõ mismatch report |

## Ưu tiên nếu thiếu thời gian

IMG-02 Dashboard, IMG-03 Inventory, IMG-05 Analyzer, IMG-06 Finding, IMG-08 History, IMG-10 Auditor, IMG-17 CloudWatch Dashboard và IMG-20 test output. Chỉ dùng ảnh thật, có nguồn/ngày giờ; không dựng lại số liệu.

## Không dùng làm bằng chứng

- Hình minh họa tự vẽ nếu không ghi rõ “minh họa”.
- Terminal có token/password/mã xác nhận/env secret.
- Alarm/metric được cố ý tạo lỗi nhưng trình bày như trạng thái tự nhiên.
- Source local dùng để chứng minh Lambda đang chạy đúng code nếu chưa so với Lambda Console.
- CloudTrail, SNS, S3, Security Hub hoặc dịch vụ khác không có bằng chứng.
