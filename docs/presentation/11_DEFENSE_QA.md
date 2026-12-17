# 11. Câu hỏi phản biện kỹ thuật

## Kiến trúc và API

### 1. CloudGuard giải quyết bài toán gì?
Gom kiểm kê IAM, một tập rule rà soát cấu hình, score/findings và lịch sử quét. Nó không thay đánh giá quyền hiệu lực toàn diện.

### 2. Vì sao API Gateway/Lambda nằm giữa app và IAM?
Mobile app không nên mang IAM credential. Lambda dùng credential runtime để gọi IAM/DynamoDB; API kiểm token/RBAC và giữ credential ở server.

### 3. Access Token khác ID Token trong dự án thế nào?
Scanner yêu cầu token_use=access. Flutter chủ động kiểm token type; Lambda authorization.py cũng kiểm claim. ID Token không được dùng làm token Scanner.

### 4. JWT Authorizer đã đủ chưa? Vì sao Lambda kiểm tiếp?
Authorizer xác thực JWT và chuyển claims vào context; Lambda kiểm token_use, sub, groups và action. Cấu hình issuer/audience triển khai phải được xác minh trên Console.

### 5. Admin/Auditor được chọn ra sao?
Từ cognito:groups. Admin có inventory/scan/read; Auditor chỉ read; Admin được ưu tiên nếu có cả hai groups. Backend áp quyền lần nữa.

### 6. User đăng ký mới có tự được Scanner access không?
Không. SignUp/ConfirmSignUp tạo và xác nhận user; app không có API tự gán group. Quản trị viên phải cấp group riêng.

### 7. Tại sao không gửi role trong request body?
Client có thể giả mạo. Backend lấy groups từ JWT claims đã xác thực, không dựa vào role do Flutter gửi.

## Risk Analyzer

### 8. Score 67 được tính ra sao?
100 trừ tổng penalty: CRITICAL 25, HIGH 15, MEDIUM 8, LOW 3 mỗi finding; điểm thấp nhất 0. Ví dụ 1 CRITICAL + 1 MEDIUM = 67. Không suy diễn severity của scan thật nếu thiếu breakdown.

### 9. Đây có phải điểm AWS chính thức?
Không. score_type là CLOUDGUARD_HEURISTIC; weights/rules do đồ án định nghĩa.

### 10. PARTIAL có nghĩa gì?
Một số bước phân tích có lỗi và được ghi trong errors. Lambda trả PARTIAL và security_score=null; UI cần đọc coverage/errors thay vì coi null là 0.

### 11. Analyzer kiểm tra toàn bộ IAM không?
Không. Chỉ STANDARD roles được phân tích; nhóm roles khác bị skip; groups_analyzed=false. Không đánh giá đầy đủ policies của users/groups, effective permissions, SCP, boundary/session policy và mọi conditions.

### 12. CloudGuard có tự sửa phát hiện không?
Không. App trình bày evidence/khuyến nghị, không sửa policy hoặc thu hồi key.

## History/CloudWatch

### 13. scan_id khác scan_key như thế nào?
scan_id là ID lần quét; scan_key là sort key ghép timestamp và scan_id, dùng cho action detail. Không thay scan_key bằng scan_id.

### 14. Khi nào app gửi scan_completed?
Sau response scan mới có COMPLETED/PARTIAL và storage.saved=true. Nếu request/lưu lỗi hoặc không xác nhận lưu thì không gửi scan_completed.

### 15. ScanFailedCount biểu diễn gì?
Ingestion phát Count=1 khi nhận scan_failed hợp lệ từ client. Đây là metric client-reported, không tự phát hiện lỗi Lambda/IAM.

### 16. Android Alerts có phải CloudWatch Alarm?
Không. Android Alerts hiển thị findings từ kết quả scan latest/detail. CloudWatch Alarm là đối tượng monitor metric trên Console. alert_read ghi thao tác xem; alert_resolved không có trong contract.

### 17. Telemetry bảo đảm exactly-once không?
Không. Queue tuần tự, timeout và capacity cap; không retry vô hạn. Dedup fingerprint chỉ áp dụng client_error 60 giây; scan events không dedup. Sự kiện có thể mất hoặc lặp.

## Bảo mật/công nghệ/test

### 18. Token lưu ở đâu?
CognitoSession giữ Access/ID/Refresh Token trong RAM. Không thấy package secure storage. Session không được chứng minh là persistent sau khi app khởi động lại.

### 19. App dùng flutter_appauth/Cognito SDK không?
Không thấy call flutter_appauth trong lib. Cognito API được gọi qua http; AppAuth còn khai báo và plugin được native registrant thêm nhưng không phải sign-in flow hiện hành. Không có AWS SDK Flutter.

### 20. Lambda execution role có least privilege không?
Python source cho biết API calls; repo không có policy của role đang deploy. Cần đối chiếu IAM Console trước khi khẳng định.

### 21. Flutter tests PASS có chứng minh AWS live không?
Không. Test dùng MockClient/fixtures; xác nhận parser/state/error cases, không xác nhận Cognito/API Gateway/IAM/DynamoDB/CloudWatch.

### 22. Có cross-account scan không?
Không thấy AssumeRole trong source. Scanner dùng credential mặc định môi trường Lambda; chưa chứng minh cross-account support.

### 23. Pre-SignUp có phải Ingestion Lambda không?
Không. Pre-SignUp gọi Cognito ListUsers để phát hiện email trùng; Ingestion xử lý telemetry và metric. Trigger attachment hiện tại chưa xác minh.

### 24. Phải che thông tin gì khi demo?
Token, password, confirmation code, email/username, Cognito sub, AWS account ID, full ARN, raw environment/config secrets và log có PII. Public config chỉ nên hiện khi thật sự cần.

## Căn cứ

[05. Thuật toán](05_RISK_ANALYSIS_ALGORITHM.md), [06. Bảo mật](06_SECURITY_ARCHITECTURE.md), [10. Kiểm thử](10_TEST_RESULTS.md).
