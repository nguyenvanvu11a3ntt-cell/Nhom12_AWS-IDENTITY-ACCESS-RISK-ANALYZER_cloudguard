# CloudGuard – AWS Identity & Access Risk Analyzer

CloudGuard là ứng dụng Flutter dành cho Android, dùng Cognito để đăng nhập và gọi API AWS để kiểm kê, phân tích rủi ro IAM và xem lịch sử quét. Ứng dụng hiển thị kết quả do Backend trả về. Khi API lỗi, ứng dụng hiển thị lỗi và không thay bằng dữ liệu mẫu.

## Kiến trúc

```text
Flutter → Cognito User Pool (đăng ký, xác nhận, đăng nhập, làm mới phiên)
        → API Gateway HTTP API (Cognito Access Token)
           ├─ POST /scanner → CloudGuard-IAM-Scanner → IAM
           │                                       → DynamoDB Scan History
           └─ POST /events  → CloudGuard-CW-Ingestion → CloudWatch Logs
                                                        → ScanFailedCount
                                                        → Dashboard / Alarm
```

Region hiện cấu hình là `ap-southeast-2`. API base là `https://j4edfrr4bf.execute-api.ap-southeast-2.amazonaws.com`. Cognito User Pool là `ap-southeast-2_1679Ww1F6`, App Client là `pi9ec7d6kbs05ec352gr4ihig`. Đây là định danh cấu hình công khai của ứng dụng. Không đặt khóa IAM, mật khẩu hoặc token vào source.

## Cấu trúc mã nguồn

| Đường dẫn | Chức năng |
| --- | --- |
| `lib/main.dart` | Điểm vào, màn hình đăng nhập, điều hướng và tạo state theo phiên |
| `lib/services/cognito_*` | Đăng ký, xác nhận email, đăng nhập và làm mới Access Token trong bộ nhớ |
| `lib/services/scanner_api_service.dart` | Gọi `/scanner`, kiểm tra phản hồi và ánh xạ lỗi HTTP |
| `lib/services/cloudwatch_telemetry_service.dart` | Gửi sự kiện `/events` theo thứ tự trong phiên, giới hạn hàng đợi và thời gian chờ |
| `lib/services/flutter_error_monitor.dart` | Chẩn đoán FlutterError cục bộ và khử trùng `client_error` theo phiên |
| `lib/models/` | Mô hình tài nguyên IAM, kết quả quét, lịch sử và quyền |
| `lib/state/cloudguard_store.dart` | Trạng thái nghiệp vụ, kiểm tra quyền giao diện và bỏ kết quả của phiên cũ |
| `lib/screens/` | Tổng quan, kiểm kê IAM, phân tích, cảnh báo, lịch sử và đăng ký |
| `lib/widgets/coverage_section.dart` | Hiển thị phạm vi phân tích và dữ liệu có thể mở rộng |
| `backend/iam-scanner/` | Source `CloudGuard-IAM-Scanner` 4.0.0, gồm phân quyền, kiểm kê IAM, phân tích rủi ro và DynamoDB history |
| `backend/cw-ingestion/` | Source `CloudGuard-CW-Ingestion` 1.0.0 cho telemetry và metric `ScanFailedCount` |
| `backend/cognito-pre-signup/` | Cognito Pre-SignUp riêng, được giữ nguyên khi đồng bộ hai Lambda trên |
| `backend/README.md` | Cấu trúc Backend, API Contract, RBAC, cấu hình source và hướng dẫn đóng gói triển khai |
| `test/` | Kiểm thử cục bộ bằng HTTP giả lập trong môi trường test |

## Phân quyền

| Nhóm Cognito | Inventory | Scan | Latest, history, detail |
| --- | --- | --- | --- |
| `CloudGuard-Admins` | Có | Có | Có |
| `CloudGuard-Auditors` | Không | Không | Có |
| Nhóm khác hoặc không có nhóm | Không | Không | Không |

Nếu có cả hai nhóm, Admin được ưu tiên. Flutter đọc claim `cognito:groups` từ Access Token để điều chỉnh giao diện. API Gateway và Lambda phải xác thực và quyết định quyền truy cập cuối cùng. Khi đăng xuất hoặc đăng nhập lại, phiên cũ bị vô hiệu hóa ở phía ứng dụng và kết quả đang chờ của phiên đó bị bỏ qua.

## API Scanner

Source Lambda Scanner hiện có trong `backend/iam-scanner`. Contract, cấu trúc response theo action, cấu hình cần đối chiếu khi triển khai và giới hạn phân tích được ghi chi tiết trong [backend/README.md](backend/README.md). Source được đồng bộ từ ZIP có SHA256 đã xác minh; việc này không xác nhận cấu hình Lambda trên AWS.

Gửi `POST /scanner` với `Content-Type: application/json` và `Authorization: Bearer <Cognito Access Token>`. Các action được phân biệt trong JSON.

| Action | Nội dung yêu cầu | Kết quả |
| --- | --- | --- |
| `inventory` | `{"action":"inventory"}` | Summary và danh sách Users, Roles, Groups, Policies |
| `scan` | `{"action":"scan"}` | `analysis`, `data`, `storage`, `scan_id`, thời gian xử lý |
| `latest` | `{"action":"latest"}` | Bản ghi gần nhất hoặc `data: null` |
| `history` | `{"action":"history","limit":20}` | `items`, `has_more`, `next_cursor`, `count` |
| `detail` | `{"action":"detail","scan_key":"<khóa từ lịch sử>"}` | Bản ghi chi tiết |

Ứng dụng dùng `next_cursor` do Backend trả về cho trang tiếp theo. `scan_key` là khóa sắp xếp của DynamoDB, được giữ riêng với `scan_id`. Với kết quả `scan` mới, chỉ xác nhận đã lưu khi `storage.saved` bằng `true`. Với bản ghi đọc thành công từ `latest`, `history` hoặc `detail`, trường này có thể vắng mặt.

Phản hồi thành công có `success: true`. Kết quả `scan` chứa `scan_id`, `analysis`, `data` và `storage`. Trong `analysis`, Flutter đọc `security_score`, `score_type`, `total_findings`, `severity_counts`, `findings`, `scan_status`, `coverage` và `errors`. Mỗi finding có `rule_id`, `severity`, `resource_type`, `resource_name`, `title`, `description`, `recommendation` và `evidence`. `storage` có `saved`, `scan_key` và có thể có `table_name`.

`latest` và `detail` trả bản ghi trong `data`. `history` trả danh sách trong `data.items`. Bản ghi lịch sử chứa các trường phân tích ở cấp bản ghi, cùng `scan_id`, `scan_key` và `timestamp`. `inventory` trả `data.summary` cùng các danh sách `users`, `roles`, `groups`, `policies`.

`COMPLETED` và `PARTIAL` được giữ nguyên. Điểm có thể là `null`, đặc biệt với kết quả `PARTIAL`. Ứng dụng không tự tính điểm. Không tự động gửi lại `scan` khi timeout vì yêu cầu trước có thể đã tạo bản ghi DynamoDB.

HTTP 400 báo yêu cầu không hợp lệ, 401 yêu cầu đăng nhập lại, 403 báo thiếu quyền, 404 báo không tìm thấy, 429 báo quá nhiều yêu cầu và 5xx báo lỗi dịch vụ. Mất mạng, timeout và JSON sai được hiển thị thành lỗi. Timeout Scanner mặc định 30 giây.

## Phân tích rủi ro IAM

Theo mô tả nghiệp vụ của Scanner phiên bản 4, các quy tắc gồm R01 người dùng có mật khẩu chưa bật MFA, R02 khóa truy cập quá 90 ngày, R03 khóa ít sử dụng, R04 vai trò có AdministratorAccess, R05 policy có Action và Resource wildcard, R06 wildcard theo dịch vụ, R07 trust policy có wildcard principal, R08 policy do khách hàng quản lý chưa dùng, R09 chính sách mật khẩu chưa đạt yêu cầu và R10 Root MFA chưa bật.

Điểm bảo mật là điểm heuristic của CloudGuard, không phải điểm chính thức của AWS. Bộ phân tích chưa bao phủ toàn bộ quyền hiệu lực, chính sách của User/Group và một số vai trò hệ thống. Giao diện hiển thị phạm vi và giới hạn theo dữ liệu Backend cung cấp. CloudGuard chưa tự động sửa IAM Policy hay xóa tài nguyên.

## DynamoDB và lịch sử

`CloudGuard-Scan-History` sử dụng `account_id` làm partition key và `scan_key` làm sort key. Flutter chỉ đọc lịch sử qua Scanner API. Kết quả mới chỉ được báo lưu thành công khi Backend xác nhận `storage.saved: true`. Nếu xác nhận thiếu hoặc bằng `false`, ứng dụng hiển thị cảnh báo lưu lịch sử.

## CloudWatch Telemetry

Source Lambda Ingestion hiện có trong `backend/cw-ingestion`. Allowlist event, trường metadata, response, metric và điểm khác biệt về quyền được mô tả trong [backend/README.md](backend/README.md).

`POST /events` nhận `app_started`, `scan_started`, `scan_completed`, `scan_failed`, `alert_read` và `client_error`. `scan_failed` và `client_error` có `status: error`. Các sự kiện còn lại có `status: success`. Metadata của `scan_completed` giữ `scanStatus`, `securityScore` và trạng thái lưu. `PARTIAL` đã lưu vẫn có thể phát `scan_completed`.

Telemetry chạy trong hàng đợi có giới hạn theo phiên, với thời gian chờ mặc định 8 giây cho mỗi bước lấy token và HTTP. Luồng quét không chờ hàng đợi. Khi phiên thay đổi, sự kiện đang chờ của phiên cũ bị bỏ qua. Yêu cầu HTTP đã gửi có thể vẫn đến máy chủ. Khi quá tải, timeout hoặc mất mạng, sự kiện có thể bị mất. Không có bảo đảm giao nhận đúng một lần.

Payload có `eventName`, `status`, `source: android`, `timestamp` theo UTC, `metadata` và `durationMs` khi có. Metadata của lần quét có thể chứa `scanId`, `scanStatus`, `securityScore`, `findingsCount`, `storageSaved` hoặc `errorType`, `httpStatus`. Ứng dụng lọc một số khóa nhạy cảm và không gửi nội dung stack trace hoặc token trong payload. Token được gửi qua header Authorization để API Gateway xác thực.

`client_error` chỉ gửi loại exception trong metadata và chỉ cho Admin/Auditor. Cùng một mã băm lỗi được giới hạn một lần mỗi 60 giây trong phiên. Bộ nhớ giữ tối đa 128 mã băm và có thể loại mục cũ khi đầy. Các sự kiện quét không dùng bộ khử trùng này. Flutter vẫn báo lỗi mặc định ở mỗi lần phát sinh. `app_started` cũng chỉ được gửi sau đăng nhập thành công nếu claim Cognito thuộc Admin hoặc Auditor.

Màn hình History phân biệt phản hồi rỗng thành công với lỗi API/mạng. Trạng thái Backend chưa có bản ghi chỉ xuất hiện khi request thành công trả danh sách rỗng.

## Chẩn đoán FlutterError khi chạy debug

Ở chế độ debug, ứng dụng ghi exception, stack trace, library, context, màn hình và vị trí nguồn nếu xác định được. Các mẫu thông tin xác thực thường gặp được che trong phần chẩn đoán bổ sung. Kiểm tra log trước khi chia sẻ vì Flutter có thể tự in thông tin chẩn đoán mặc định.

```powershell
flutter run -d <device-id> 2>&1 | Tee-Object -FilePath flutter-diagnostic.log
```

Tái hiện thao tác trên Android, rồi tìm `CloudGuard chẩn đoán FlutterError`, `RenderFlex` và `EXCEPTION CAUGHT` trong log. Các test giao diện dùng dữ liệu cục bộ ở 320 × 640, 360 × 640 và 393 × 852, với tỷ lệ chữ 1.0, 1.2 và 1.5. Test không xác nhận nguyên nhân của các lỗi từng được ghi trên CloudWatch.

`CloudGuard-CW-Ingestion` ghi log có cấu trúc và phát metric `CloudGuard/Monitoring: ScanFailedCount` cho `scan_failed` theo cấu hình AWS được cung cấp. Metric này do client báo cáo. Dashboard `CloudGuard-Monitoring-Dashboard` có thể chứa dữ liệu kiểm thử. Alarm `CloudGuard-ScanFailed-Alarm` chưa cấu hình gửi thông báo bên ngoài theo cấu hình được cung cấp. `alert_read` ghi nhận thao tác xem finding. Ứng dụng không có chức năng xử lý cảnh báo lưu lâu dài.

## Chạy ứng dụng

```powershell
cd D:\cloudguard-main
flutter run -d <device-id>
```

Đăng nhập bằng tài khoản Cognito đã được cấp nhóm phù hợp. App Client cần hỗ trợ `USER_PASSWORD_AUTH` và `REFRESH_TOKEN_AUTH`. Phiên chỉ được giữ trong bộ nhớ ứng dụng.

## Kiểm thử cục bộ

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

APK debug nằm tại `build/app/outputs/flutter-apk/app-debug.apk`. Các test dùng HTTP giả lập và không chứng minh AWS đã nhận yêu cầu.

## Kiểm thử trên Android với AWS

1. Đăng nhập bằng tài khoản Admin và kiểm tra Tổng quan tải `latest`.
2. Mở IAM để kiểm tra `inventory`. Mở Phân tích và chủ động nhấn bắt đầu quét một lần. Thao tác này tạo bản ghi lịch sử nếu Backend lưu thành công.
3. Kiểm tra trạng thái lưu, điểm, phạm vi, phát hiện và chi tiết trong Lịch sử. Đối chiếu `scan_started` và kết quả trong CloudWatch Logs.
4. Đăng xuất, đăng nhập bằng Auditor. Kiểm tra chỉ có quyền xem kết quả đã lưu, không có nút quét hoặc kiểm kê trực tiếp.
5. Với tài khoản không thuộc hai nhóm, kiểm tra màn hình từ chối truy cập Scanner.
6. Kiểm tra lỗi mạng bằng cách ngắt mạng trên thiết bị, sau đó kết nối lại và tải lại dữ liệu. Không tự động quét lại sau timeout.

## Giới hạn và bằng chứng

Source Lambda Scanner và Ingestion hiện có trong workspace và được đối chiếu với contract Flutter. ZIP không chứa runtime, execution role, timeout, memory, API Gateway settings hoặc IaC, nên cấu hình triển khai AWS chưa được xác minh. Không có deploy hoặc lời gọi AWS trong giai đoạn 15. Người dùng đã báo cáo kiểm thử Android với Admin, Auditor và tài khoản thường cùng 0 `client_error` trên CloudWatch phiên ngày 16/12/2026. Log/ảnh chưa được lưu trong workspace để xác minh độc lập.

## Kết quả giai đoạn 14

Ngày 15/12/2026, `flutter analyze` không báo lỗi, `flutter test` đạt 38 kiểm thử và `flutter build apk --debug` thành công. APK debug có dung lượng 198.140.532 byte. Rà soát source và nội dung APK theo mẫu khóa AWS, khóa riêng và JWT không tìm thấy kết quả. Việc rà soát theo mẫu có giới hạn và không bảo đảm phát hiện mọi loại bí mật.

Các kiểm thử cục bộ dùng HTTP giả lập. Chưa thực hiện đăng nhập, quét và đối chiếu CloudWatch trên Android với AWS trong giai đoạn này.

## Kết quả giai đoạn 15

Ngày 16/12/2026, `flutter analyze` không báo lỗi, `flutter test` đạt 55/55 test và `flutter build apk --debug` thành công. APK cuối có dung lượng 198.149.677 byte. Test bao gồm role gating telemetry, parse metadata Inventory từ response envelope và phân biệt lịch sử rỗng với lỗi API. Xem [báo cáo nghiệm thu](docs/ACCEPTANCE_REPORT.md) để biết phạm vi, kết quả người dùng cung cấp và các bước cần kiểm thử lại trên Android.

## Video Demo
https://youtube.com/watch?v=9sjTARUESzg&si=x0OWWYYKpvBKtT6K
