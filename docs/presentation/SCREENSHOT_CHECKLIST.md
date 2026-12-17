# Checklist ảnh cho bộ slide 10 trang

Chụp trực tiếp app/Console. Ghi timestamp, region, nguồn khi phù hợp. Che password, token, email/username, sub, account ID, full ARN, key ID, request ID và dữ liệu tài nguyên nhạy cảm. Không dựng số liệu hoặc cố tình phát sinh lỗi.

| Mã | Tên file | Thao tác | Nội dung cần thấy | Slide | Che/ghi chú |
|---|---|---|---|---:|---|
| P01 | p01-cloudguard-cover.png | Android mở Login/Dashboard | Tên và giao diện CloudGuard | 1 | Che notification/định danh |
| P02 | p02-problem-flow.png | Chèn sơ đồ tự vẽ | Manual review→inventory→findings→history | 2 | Ghi “minh họa” |
| P03 | p03-dashboard.png | App Admin → Dashboard | Latest/status/score nếu có | 3 | Ghi timestamp/nguồn |
| P04 | p04-tech-stack.png | Editor mở pubspec/lock/Android config | Dependencies/versions/build facts | 4 | Không chụp local.properties |
| P05 | p05-architecture.png | Render Mermaid trong SYSTEM_ARCHITECTURE | Android–Cognito–API–Lambda–AWS | 5 | Ghi “theo source/tài liệu” |
| P06 | p06-cognito-groups.png | Console → Cognito → User pool → Groups | Admin/Auditor groups | 6 | Che users/email/sub/account |
| P07 | p07-api-routes.png | API Gateway → API → Routes/Authorization | POST routes/authorizer nếu xác nhận | 6 | Che token/account |
| P08 | p08-iam-inventory.png | Android Admin → IAM | Resource categories/data | 7 | Che name/ARN/account |
| P09 | p09-analyzer-result.png | Android Admin → Analyzer → scan có chủ đích | Status/score/findings | 7 | Ghi thời gian/nguồn |
| P10 | p10-finding-coverage.png | Mở finding detail/Coverage | Rule/severity/evidence/recommendation/scope | 7 | Che identifiers |
| P11 | p11-dynamodb-history.png | DynamoDB → Tables → CloudGuard-Scan-History → Explore items | Key schema/record | 8, 9 | Che account_id/scan_key/details |
| P12 | p12-app-history.png | App → History → mở record | Time/status/score/summary | 8, 9 | Che scan IDs |
| P13 | p13-lambda-overview.png | Lambda → function → Overview | Function/monitoring | 5, 8 | Che ARN/env |
| P14 | p14-cloudwatch-logs.png | CloudWatch → Logs → Ingestion log group | Structured event/time/status | 8, 9 | Che request ID/PII |
| P15 | p15-cloudwatch-dashboard.png | CloudWatch → Dashboards → CloudGuard-Monitoring-Dashboard | Widgets/time range | 8, 9 | Có thể chứa test data |
| P16 | p16-cloudwatch-alarm.png | CloudWatch → Alarms → CloudGuard-ScanFailed-Alarm | Metric/state chụp tại thời điểm đó | 8 | Không cố tình tạo lỗi |
| P17 | p17-admin-login.png | Android Login Admin → Dashboard | Admin session | 6, 9 | Không lộ password/token |
| P18 | p18-auditor-readonly.png | Logout/login Auditor → History | Read-only view | 3, 6, 9 | Che định danh |
| P19 | p19-no-access.png | Login user không có group | Scanner denied state | 3, 6, 9 | Che định danh |
| P20 | p20-test-results.png | Mở kết quả nghiệm thu đã lưu | Analyze/Test/Build result | 9 | Ghi “đã báo cáo trước, không chạy lượt này” |
| P21 | p21-apk-metadata.png | Properties/hash metadata đã lưu | Artifact path/size/hash | 9 | Hash cũ khác; chưa khẳng định APK demo |
| P22 | p22-limitations.png | Chụp slide tổng kết | Coverage/heuristic/no auto-remediation | 10 | Ghi rõ là giới hạn source |

## Ưu tiên
P03, P08–P12, P14–P16, P18, P20. AWS screenshots phải lấy từ Console hiện tại; source local không chứng minh Lambda live cùng version. Snapshot 9 records/15:37:49/score 67/findings 2 nếu không chụp lại phải caption là dữ liệu người dùng cung cấp. Không dùng ảnh có thông tin chưa thể che an toàn.
