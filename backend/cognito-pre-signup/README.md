# Cognito Pre-SignUp kiểm tra email trùng

`lambda_function.py` xử lý trigger `PreSignUp_SignUp`. Hàm gọi `ListUsers` trong User Pool và từ chối email đã tồn tại, kể cả tài khoản chưa xác nhận. Các loại trigger khác được chuyển tiếp nguyên trạng. Hàm không tự xác nhận tài khoản.

## Thông tin triển khai

Runtime Python 3.12, handler `lambda_function.lambda_handler`. Vai trò thực thi cần quyền `cognito-idp:ListUsers` giới hạn vào User Pool phù hợp. Cognito cần quyền gọi Lambda. Trigger Pre-SignUp của mỗi User Pool chỉ trỏ tới một hàm.

`ListUsers` có tính nhất quán cuối cùng. Kiểm tra email trùng khi xác nhận alias của Cognito vẫn là lớp kiểm tra cuối trong trường hợp đăng ký đồng thời. Người dùng có tài khoản chưa xác nhận cần tiếp tục xác nhận tài khoản đó.

Source này dành riêng cho Cognito Pre-SignUp. Không dùng làm handler cho `CloudGuard-CW-Ingestion`.
