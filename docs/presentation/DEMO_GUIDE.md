# Kịch bản demo CloudGuard (5–7 phút)

## Chuẩn bị
- Mở CloudGuard trên Android đã cài APK được xác nhận; chuẩn bị Internet và tài khoản Cognito Admin/Auditor có group. Không ghi credential trong slide/quay màn hình.
- Mở AWS Console ở region ap-southeast-2 tại Cognito, API Gateway, Lambda, IAM, DynamoDB, CloudWatch.
- Scan thật có thể thêm bản ghi DynamoDB. Chỉ bấm một lần có chủ đích; không scan trong lúc chuẩn bị slide.
- Chuẩn bị ảnh dự phòng có timestamp/nguồn. Nếu live lỗi, nói đúng trạng thái và dùng ảnh đã chụp, không thay dữ liệu giả.
- Không thay cấu hình AWS hoặc cố tình tạo lỗi.

## Timeline khoảng 6 phút

| Thời gian | Thao tác | Điểm trình bày |
|---|---|---|
| 0:00–0:30 | Nêu bài toán và sơ đồ | Mobile không giữ AWS key; Cognito/API/Lambda phân chia trách nhiệm |
| 0:30–1:00 | Đăng nhập Admin đã chuẩn bị | Access Token dùng cho API; không lộ password |
| 1:00–1:35 | Dashboard | Latest từ Backend; không tự scan |
| 1:35–2:10 | IAM Inventory | Users/Roles/Groups/Policies, role types |
| 2:10–3:15 | Analyzer, bắt đầu đúng một scan | Findings, heuristic score, coverage, lưu history |
| 3:15–3:50 | Finding detail/Coverage | Evidence, recommendation, giới hạn |
| 3:50–4:25 | History → detail | DynamoDB qua API; detail theo scan_key |
| 4:25–5:10 | Logout → Auditor → History | Quyền đọc, không scan/inventory |
| 5:10–5:35 | User không có group nếu đủ thời gian | Scanner bị chặn |
| 5:35–6:10 | CloudWatch Logs/Dashboard/Alarm | Structured log; metric scan_failed do client gửi |
| 6:10–6:30 | Kết luận | Heuristic và giới hạn |

Nếu demo ngắn, bỏ bước tài khoản thường và dùng ảnh Console đã chụp. Không nói snapshot cũ là kết quả live mới.

## Các bước trên Android
1. Mở app và đăng nhập Admin đã chuẩn bị.
2. Dashboard: đọc latest; không tự kích hoạt scan.
3. Navigation → IAM: xem Users, Roles, Groups, Policies; detail tùy thời gian.
4. Navigation → Analyzer: bắt đầu một scan có chủ đích; đợi status/score/findings/storage.
5. Mở finding detail và Coverage.
6. Navigation → History: refresh rồi mở một record.
7. Logout trên app bar; đăng nhập Auditor, mở History/detail và chỉ xem.
8. Có thể thử tài khoản không thuộc hai group; kết thúc phiên.

Dùng nhãn thực tế trên thiết bị nếu khác ảnh cũ.

## Mở các màn hình AWS Console
- Cognito → User pools → CloudGuard pool → Groups/Users: group configuration; che email/sub.
- API Gateway → APIs → CloudGuard-Events-API → Routes/Authorization: trình bày route/authorizer nếu Console hiện; không mở header/token.
- Lambda → Functions → CloudGuard-IAM-Scanner hoặc CloudGuard-CW-Ingestion → Overview/Monitor: không sửa config; che environment/ARN nhạy cảm.
- IAM → Users/Roles/Policies: nguồn inventory; che identifiers.
- DynamoDB → Tables → CloudGuard-Scan-History → Explore items: che account_id/scan_key/evidence.
- CloudWatch → Logs → ingestion log group; Metrics → CloudGuard/Monitoring → ScanFailedCount; Dashboards → CloudGuard-Monitoring-Dashboard; Alarms → CloudGuard-ScanFailed-Alarm. Không đổi threshold/query/state.

Nếu tên hay cấu hình Console khác tài liệu, ghi lại giá trị thực tế thay vì suy đoán.

## Lời giải thích khi demo
- UI role gating chỉ hỗ trợ trải nghiệm; Backend là nguồn phân quyền.
- PARTIAL giữ score null.
- scan_completed chỉ sau khi xác nhận lưu; scan_failed là event riêng.
- App Alerts hiển thị findings, khác CloudWatch Alarm.
- 9 history records, giờ 15:37:49, score 67/findings là snapshot người dùng cung cấp; chụp lại nếu muốn nói về trạng thái live.
