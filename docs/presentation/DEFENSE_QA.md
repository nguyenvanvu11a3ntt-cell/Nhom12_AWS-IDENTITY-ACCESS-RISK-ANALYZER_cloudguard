# Câu hỏi và trả lời phản biện kỹ thuật

## Bài toán
**1. CloudGuard giải quyết gì?**  
Tạo quy trình inventory IAM, rà soát theo rule và lưu history/telemetry. Findings giúp ưu tiên xem xét, không kết luận toàn tài khoản an toàn.

**2. Vì sao không kiểm tra IAM thủ công?**  
Ứng dụng làm quy trình lặp lại nhất quán và lưu kết quả có cấu trúc; quản trị viên vẫn đánh giá context.

**3. App có tự sửa policy/key không?**  
Không. Source hiện không có auto-remediation hoặc xóa tài nguyên.

## Kiến trúc và bảo mật
**4. Vì sao không nhúng Access Key AWS vào app?**  
App dùng Cognito Access Token với API Gateway; Lambda dùng execution role. Key tĩnh trong APK có thể bị trích xuất.

**5. JWT được xác minh ở đâu?**  
Theo thiết kế, API Gateway JWT Authorizer xác thực token; Lambda kiểm claims/action. Flutter decode group để dựng UI, không xác minh chữ ký.

**6. Admin và Auditor khác nhau thế nào?**  
Admin có inventory/scan/latest/history/detail; Auditor chỉ latest/history/detail; nhóm khác bị chặn Scanner. Backend quyết định cuối.

**7. Token lưu thế nào?**  
Trong RAM session; service thử refresh khi Access Token gần hết hạn. Không thấy persistent secure-storage package trong dependency/source.

**8. App gọi DynamoDB trực tiếp không?**  
Không. App gọi Scanner API; Lambda repository gọi DynamoDB qua Boto3.

## Thuật toán
**9. Security Score 67 nghĩa là gì?**  
Score heuristic = 100 trừ penalty (25/15/8/3 theo severity), tối thiểu 0. Ví dụ 1 Critical + 1 Medium = 67; không phải AWS score.

**10. Vì sao scan có thể PARTIAL?**  
Một số operation/đối tượng có lỗi. Backend báo errors/coverage và để score null để không coi dữ liệu một phần là hoàn chỉnh.

**11. Có phân tích hết Effective Permissions không?**  
Không. Chưa hợp nhất đủ group/user policies, SCP, permission boundaries, session policies, trust chain và condition runtime. Group policies không được phân tích.

**12. Vì sao bỏ qua một số role?**  
Inventory phân loại theo path; analyzer tập trung STANDARD. SERVICE_LINKED/AWS_SYSTEM ghi skipped để không coi mọi role AWS là rủi ro.

**13. Mốc access key 90 ngày từ đâu?**  
Là ngưỡng heuristic trong source CloudGuard, không phải mặc định AWS.

## History và telemetry
**14. History dùng khóa nào?**  
DynamoDB account_id + scan_key; cursor do backend trả; detail theo scan_key, khác scan_id.

**15. ScanFailedCount chứng minh điều gì?**  
Đếm event scan_failed do client gửi và Ingestion chấp nhận; không tự phát hiện mọi lỗi hệ thống.

**16. Telemetry đảm bảo exactly-once không?**  
Không. Queue hữu hạn, timeout/session cancellation; dedupe 60 giây chỉ cho client_error cục bộ.

**17. App Alerts có phải CloudWatch Alarm?**  
Không. App hiển thị findings từ scan; Alarm CloudWatch đánh giá metric riêng.

**18. Pre-SignUp có phải Ingestion?**  
Không. Pre-SignUp source kiểm email trùng bằng Cognito ListUsers; Ingestion nhận telemetry. Repo không chứng minh trigger đang gắn live.

## Bằng chứng
**19. 55/55 test chứng minh AWS chạy?**  
Không. Là test cục bộ theo nghiệm thu, dùng mock HTTP. Cần log/ảnh Console cho live proof.

**20. Kết quả AWS nào được cung cấp?**  
9 records; latest 16/12/2026 15:37:49; score 67; hai findings (1 Critical, 1 Medium); COMPLETED; giao diện roles đã thử. Đây là thông tin người dùng cung cấp, chưa xác minh lượt này.

**21. Thiếu bằng chứng triển khai nào?**  
Cấu hình JWT issuer/audience, Lambda runtime/role, Cognito trigger, DynamoDB config và Alarm actions cần đối chiếu Console hiện tại.

**22. APK hiện tại có thể phát ngay không?**  
Báo cáo cũ ghi build PASS nhưng hash/size artifact đang có từng khác báo cáo. Cần đối chiếu APK đã cài với file trước khi phát.

**23. Vì sao DynamoDB phù hợp?**  
Partition theo tài khoản, sort theo lần quét, hỗ trợ latest/history/detail; truy cập được giữ phía Lambda.

**24. Dashboard có thể chứa dữ liệu test không?**  
Có thể. Ghi thời điểm và nguồn, đối chiếu Logs/Metric; không gọi biểu đồ cũ là dữ liệu live mới.
