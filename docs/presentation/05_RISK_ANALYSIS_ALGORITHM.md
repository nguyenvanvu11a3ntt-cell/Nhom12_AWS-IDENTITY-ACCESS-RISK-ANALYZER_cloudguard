# 05. Thuật toán phân tích rủi ro IAM

Nguồn triển khai: backend/iam-scanner/risk_analyzer.py. Bộ phân tích là rule-based heuristic; nó không tự suy luận toàn bộ quyền hiệu lực của IAM.

## Các rule hiện có

| Rule | Tên phát hiện và điều kiện | Severity trong source | Evidence trả về | Hướng khuyến nghị | Giới hạn cần nói |
|---|---|---|---|---|---|
| R01 | IAM User có login profile/password nhưng không có MFA device. | HIGH | Resource name; rule tập trung vào user có mật khẩu. | Bật MFA cho người dùng. | Không đánh giá xác thực bên ngoài IAM hoặc cách tổ chức quản lý credential khác. |
| R02 | Access key có Status=Active và tuổi lớn hơn 90 ngày. | HIGH | Access key được che, chỉ hiện 4 ký tự cuối và age_days. | Rà soát nhu cầu và luân chuyển key an toàn. | Mốc 90 ngày là heuristic cấu hình trong source; không phải tiêu chuẩn AWS mặc định. |
| R03 | Access key Active không có lần sử dụng trong hơn 90 ngày; nếu không có LastUsedDate, dùng tuổi key làm số ngày chưa dùng. | MEDIUM | Key đã che và unused_days. | Xác minh trước khi vô hiệu hóa/thu hồi. | Last-used API có thể không cho thấy mọi bối cảnh sử dụng; không tự thu hồi. |
| R04 | IAM Role gắn policy ARN AWS AdministratorAccess. | HIGH | Policy ARN và role name. | Xác minh nhu cầu quản trị, áp dụng least privilege. | Phát hiện association của policy cụ thể; không tính tập permission thực tế được kế thừa ở mọi ngữ cảnh. |
| R05 | Statement Effect=Allow có cả Action=* và Resource=*. | CRITICAL nếu không có Condition; HIGH nếu có Condition. | statement_index, actions, resources, has_condition. | Giới hạn action/resource theo công việc. | Heuristic đánh dấu pattern wildcard; không giải quyết hết ý nghĩa Condition hoặc policy evaluation. |
| R06 | Statement Effect=Allow có Action kết thúc bằng :* (quyền mọi action của một service). | MEDIUM | Statement index, action/resource, condition và broad_actions. | Chỉ giữ các action cần thiết. | Không phân tích đủ service-specific condition, resource type, boundary hoặc SCP. |
| R07 | Trust policy Effect=Allow có Principal wildcard, dạng trực tiếp * hoặc wildcard trong principal map. | HIGH nếu không Condition; MEDIUM nếu có Condition. | Principal và has_condition. | Giới hạn principal có thể assume role. | Không mô phỏng toàn bộ chuỗi federation/condition và external identity. |
| R08 | Customer-managed policy không attach vào principal và không được dùng làm Permissions Boundary. | LOW | Policy name/type; không có evidence bổ sung trong source. | Rà soát trước khi xóa. | Chỉ kiểm attachment count và boundary usage count; không xóa tự động. |
| R09 | Không có custom account password policy, hoặc MinimumPasswordLength < 14, hoặc PasswordReusePrevention < 24. | MEDIUM | Danh sách issues, hoặc phát hiện không có policy. | Đánh giá password policy theo yêu cầu tổ chức. | Chỉ kiểm hai ngưỡng trong source; không kết luận password posture tổng thể. |
| R10 | IAM Account Summary trả AccountMFAEnabled=0 cho root. | CRITICAL | AccountMFAEnabled; nếu thiếu giá trị, ghi error thay vì finding. | Xác minh trạng thái root và bật MFA nếu root còn khả năng đăng nhập. | Phụ thuộc dữ liệu IAM account summary; không thao tác vào root. |

## Trọng số và công thức

- CRITICAL: 25 điểm phạt mỗi finding.
- HIGH: 15 điểm phạt mỗi finding.
- MEDIUM: 8 điểm phạt mỗi finding.
- LOW: 3 điểm phạt mỗi finding.

Công thức: Security Score = max(0, 100 - (25 × số CRITICAL + 15 × số HIGH + 8 × số MEDIUM + 3 × số LOW)). Backend trả score_type=CLOUDGUARD_HEURISTIC. Flutter hiển thị giá trị này, không tính lại.

Ví dụ: 1 CRITICAL + 1 MEDIUM → 100 - 25 - 8 = 67/100. Đây là phép minh họa theo công thức; dữ liệu người dùng đã cung cấp có score=67 và 2 findings nhưng không có severity breakdown để xác nhận hai finding cụ thể thuộc mức nào.

## COMPLETED và PARTIAL

RiskAnalyzer đặt scan_status=PARTIAL nếu có errors trong quá trình kiểm tra an toàn từng operation; nếu không thì COMPLETED. Lambda Scanner đặt security_score=null khi trạng thái PARTIAL. Ứng dụng giữ null, thông báo kết quả một phần và hiển thị coverage/errors; không chuyển null thành 0 hay 100. Kết quả PARTIAL vẫn được lưu nếu thao tác DynamoDB thành công và storage.saved=true.

## Coverage, bỏ qua và phạm vi

Coverage hiện trả:

- users: số IAM Users đầu vào đã kiểm tra.
- standard_roles: số Role có type STANDARD được phân tích.
- skipped_roles: danh sách Role không thuộc STANDARD bị bỏ qua.
- groups_analyzed: luôn false trong analyzer hiện tại.
- managed_policies_checked: số policy ARN đã kiểm tra.

iam_inventory.py phân loại roles theo path: /aws-service-role/ → SERVICE_LINKED; /managed/ hoặc /aws-reserved/ → AWS_SYSTEM; phần còn lại → STANDARD. Analyzer chỉ chạy check_role với STANDARD; service-linked và AWS-system roles được đưa vào skipped_roles.

Policy document được đọc từ attached role managed policies, inline role policies và customer-managed policies thuộc Scope=Local. Source không triển khai kiểm tra policy gắn trực tiếp vào IAM Users hay policy của Groups; coverage xác nhận Groups không được phân tích. Không có tính toán complete effective permissions từ các policy, permission boundaries, session policies, SCP, trust chain và điều kiện runtime.

## Vì sao đây không phải điểm bảo mật chính thức AWS

Trọng số, ngưỡng tuổi key, pattern wildcard và quy tắc phân loại do CloudGuard định nghĩa trong risk_analyzer.py. Chúng cho một chỉ số tổng hợp dễ đọc, nhưng không phải rating được AWS chứng nhận, không thay cho IAM Access Analyzer hoặc đánh giá đầy đủ permission evaluation. Score thấp hơn không tự động có nghĩa account bị xâm nhập; score cao không chứng minh account an toàn.

## Căn cứ source

R01: [risk_analyzer.py, dòng 104](../../backend/iam-scanner/risk_analyzer.py#L104) · R02–R03: [dòng 131](../../backend/iam-scanner/risk_analyzer.py#L131) · R04: [dòng 208](../../backend/iam-scanner/risk_analyzer.py#L208) · R05–R06: [dòng 281](../../backend/iam-scanner/risk_analyzer.py#L281) · R07: [dòng 380](../../backend/iam-scanner/risk_analyzer.py#L380) · R08: [dòng 425](../../backend/iam-scanner/risk_analyzer.py#L425) · R09: [dòng 457](../../backend/iam-scanner/risk_analyzer.py#L457) · R10: [dòng 507](../../backend/iam-scanner/risk_analyzer.py#L507) · score/coverage: [dòng 579](../../backend/iam-scanner/risk_analyzer.py#L579).
