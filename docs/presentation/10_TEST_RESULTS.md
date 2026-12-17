# 10. Kết quả kiểm thử và mức độ bằng chứng

## Cách phân loại

- **PASS cục bộ:** Kết quả test/tool ghi trong Báo cáo nghiệm thu trước; không đồng nghĩa AWS live đã chạy.
- **Người dùng cung cấp:** Quan sát/ảnh/số liệu người dùng nêu; chưa đối chiếu độc lập ở lượt này.
- **Chưa kiểm thử:** Không có bằng chứng đủ để kết luận.

Giai đoạn 16 chỉ đọc source/tài liệu, tạo báo cáo và đọc metadata APK hiện tại. Không chạy Analyze/Test/Build, không gọi API, không truy cập AWS.

## Kết quả cục bộ đã ghi nhận trước đó

| Hạng mục | Kết quả trong báo cáo Giai đoạn 15 | Diễn giải |
|---|---|---|
| Flutter Analyze | PASS — No issues found | Ghi trong docs/ACCEPTANCE_REPORT.md; không chạy lại Giai đoạn 16 |
| Flutter Test | PASS — 55/55 | Local suite với mock/fixture; không gọi AWS thật |
| Flutter Debug APK build | PASS | Ghi nhận ở Giai đoạn 15; artifact đang có không khớp metadata báo cáo, xem bên dưới |
| API/RBAC/session/telemetry regressions | PASS cục bộ theo test report | Có parser, HTTP error, role gating, history empty/network, refresh/session isolation, telemetry và layout cases |
| Backend source sync | 6 Python files; hash archive/individual file và AST parse PASS | Ghi trong backend/README.md và nghiệm thu; chưa chạy lại ở Giai đoạn 16 |
| Credential pattern review | Không có pattern AWS key/password trong source runtime trong lần rà soát trước | Pattern scan có giới hạn; test fixtures dùng token giả lập |

Test source hiện có: cloudguard_store_test.dart, cognito_auth_service_test.dart, flutter_error_monitor_test.dart, history_state_test.dart, layout_stability_test.dart, phase14_test.dart, scanner_api_service_test.dart, scanner_models_test.dart, widget_test.dart. Backend README ghi ZIP không có test suite Python.

Căn cứ: [docs/ACCEPTANCE_REPORT.md, dòng 50](../ACCEPTANCE_REPORT.md#L50), [backend/README.md, dòng 22](../../backend/README.md#L22).

## AWS/Android do người dùng cung cấp

| Hạng mục | Kết quả được cung cấp | Trạng thái |
|---|---|---|
| Vai trò Android | Admin, Auditor và tài khoản thường đã kiểm tra giao diện | User-provided; không có recording/session log ở workspace |
| Kết nối thật | Trước đó app đã đăng nhập AWS, gọi scan IAM và lưu DynamoDB | User-provided trong tiến độ trước; không tái kiểm thử lượt này |
| Telemetry | Android gửi scan_started/scan_completed; CloudWatch ghi nhận 0 client_error trong phiên 16/12/2026 | User-provided; không có Logs export mới kèm theo |
| Scan History | 9 bản ghi theo ảnh/thông tin người dùng cung cấp | Snapshot người dùng; thay đổi khi có scan mới |
| Latest scan | 15:37:49 ngày 16/12/2026, score 67/100, findings 2, COMPLETED | User-provided; thiếu severity breakdown/scan JSON đi kèm |
| CloudWatch | Dashboard/Alarm được báo là đã triển khai; tiến độ trước nêu Dashboard 14 widgets và Alarm đổi OK → ALARM → OK | User-provided; chưa xác nhận trạng thái hiện tại/notification action |

Hãy chú thích nguồn/ngày bên cạnh ảnh. Không lấy các số liệu snapshot này làm mặc định runtime.

## APK hiện tại: metadata không khớp báo cáo trước

Không build lại. Đọc-only đối với file hiện tại tại build/app/outputs/flutter-apk/app-debug.apk:

- Dung lượng: 198.149.437 byte.
- SHA256: 8F4E07A3C72135CBE708566DF960548BB5D2D342594A2F9B3BA006E7FD120986.
- LastWriteTimeUtc: 16/12/2026 08:36:21.

Báo cáo Giai đoạn 15 ghi 198.149.677 byte và SHA256 a7cfdc7e781d13ccd1ba1cc7d47fbeb590f9d98d3638d63ea845e8056453d428. Vì dung lượng/hash khác nhau, không thể khẳng định file hiện có là APK được báo PASS trước đó hoặc APK đã dùng trong kiểm thử AWS. Cần xác định APK provenance trước khi phát cho hội đồng; nếu cần build lại thì cần một lượt kiểm thử riêng.

Căn cứ báo cáo cũ: [docs/ACCEPTANCE_REPORT.md, dòng 71](../ACCEPTANCE_REPORT.md#L71). Metadata file hiện tại được đọc trong Giai đoạn 16, không build.

## Chưa xác minh trong Giai đoạn 16

- Cognito đăng nhập/đăng ký/xác nhận email trên User Pool đang chạy.
- Group membership thật hiện tại và hành vi của APK hiện có trên Android.
- API Gateway issuer/audience, route authorization, integration/stage đang chạy.
- Lambda runtime/code version/environment/timeout/memory/concurrency/execution role/policies.
- IAM inventory/scan mới; các nội dung trong 9 DynamoDB items.
- CloudWatch Logs, datapoints, widget query, Alarm threshold/window/actions/state lúc hiện tại.
- External Alarm notification; tài liệu trước nói chưa cấu hình bên ngoài.
- Metric ScanFailedCount do client report, không phải AWS tự phát hiện mọi lỗi.
- Cognito Pre-SignUp source có gắn trigger vào User Pool hiện tại không.
- APK trong build output có nguồn build nào; hash hiện tại không khớp báo cáo.

## Kiểm tra trực tiếp cần hoàn tất trước nghiệm thu

1. Chốt SHA256 APK cài trên thiết bị.
2. Admin: đăng nhập, latest, inventory, một scan có chủ đích, lưu, history và detail.
3. Auditor: đăng nhập, xem latest/history/detail; xác nhận không có scan/inventory request.
4. User không thuộc group: xác nhận bị chặn Scanner và không có telemetry 403 do event app_started/client_error gửi sai quyền.
5. CloudWatch: đối chiếu timestamp/log/event/status và metric; không chỉ dựa vào UI app.
6. Lưu screenshots thật cùng ngày/region; che PII/token/ARN/account ID.
