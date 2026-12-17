
import json
import logging
import base64

from datetime import datetime, timezone
from uuid import uuid4
from botocore.exceptions import ClientError

from iam_inventory import get_inventory
from risk_analyzer import RiskAnalyzer
from scan_repository import ScanRepository
from authorization import authorize, AuthorizationError


logger = logging.getLogger()
logger.setLevel(logging.INFO)

VERSION = "4.0.0"
SERVICE_NAME = "CloudGuard-IAM-Scanner"

SUPPORTED_ACTIONS = frozenset({
    "inventory",
    "scan",
    "history",
    "detail",
    "latest"
})

repository = ScanRepository()


# ==================================================
# 1. XỬ LÝ PHẢN HỒI
# ==================================================

def response(status_code, data):

    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json; charset=utf-8",
            "Cache-Control": "no-store"
        },
        "body": json.dumps(
            data,
            ensure_ascii=False
        )
    }


def base_result(action):

    return {
        "success": True,
        "service": SERVICE_NAME,
        "version": VERSION,
        "simulated": False,
        "action": action
    }


def complete_result(result, started_at):

    completed_at = datetime.now(timezone.utc)

    result["timestamp"] = completed_at.isoformat()

    result["duration_seconds"] = round(
        (completed_at - started_at).total_seconds(),
        3
    )

    return result


# ==================================================
# 2. XỬ LÝ YÊU CẦU HTTP API
# ==================================================

def parse_http_request(event):

    if event.get("version") != "2.0":
        raise ValueError(
            "Định dạng HTTP API không được hỗ trợ"
        )

    request_context = event.get("requestContext")

    if not isinstance(request_context, dict):
        raise AuthorizationError(
            401,
            "Thiếu thông tin xác thực"
        )

    http_context = request_context.get("http", {})

    if not isinstance(http_context, dict):
        raise ValueError(
            "Thông tin HTTP không hợp lệ"
        )

    method = http_context.get("method")

    if method != "POST":
        raise AuthorizationError(
            405,
            "Phương thức HTTP không được hỗ trợ"
        )

    body = event.get("body")

    if not isinstance(body, str) or not body:
        raise ValueError(
            "Nội dung yêu cầu không hợp lệ"
        )

    if event.get("isBase64Encoded", False):

        try:
            body = base64.b64decode(
                body,
                validate=True
            ).decode("utf-8")

        except (ValueError, UnicodeError):
            raise ValueError(
                "Không thể giải mã nội dung yêu cầu"
            )

    try:
        payload = json.loads(body)

    except json.JSONDecodeError:
        raise ValueError(
            "Nội dung yêu cầu không đúng định dạng JSON"
        )

    if not isinstance(payload, dict):
        raise ValueError(
            "Dữ liệu yêu cầu phải là đối tượng JSON"
        )

    return payload


# ==================================================
# 3. KIỂM KÊ IAM
# ==================================================

def handle_inventory(started_at):

    inventory = get_inventory()

    result = base_result("inventory")

    result["source"] = "AWS_IAM"
    result["data"] = inventory

    logger.info(
        "Kiểm kê IAM thành công: %s",
        json.dumps(inventory["summary"])
    )

    return response(
        200,
        complete_result(result, started_at)
    )


# ==================================================
# 4. PHÂN TÍCH VÀ LƯU KẾT QUẢ QUÉT
# ==================================================

def handle_scan(started_at):

    scan_id = str(uuid4())

    logger.info(
        "Bắt đầu lần quét: %s",
        scan_id
    )

    inventory = get_inventory()

    analyzer = RiskAnalyzer()

    analysis = analyzer.analyze(inventory)

    if analysis["scan_status"] == "PARTIAL":
        analysis["security_score"] = None

    result = base_result("scan")

    result["source"] = "AWS_IAM"
    result["scan_id"] = scan_id
    result["data"] = inventory
    result["analysis"] = analysis

    result = complete_result(
        result,
        started_at
    )

    try:

        storage = repository.save_scan(result)

        result["storage"] = storage

        logger.info(
            "Đã lưu kết quả quét vào DynamoDB: %s",
            scan_id
        )

    except ClientError as error:

        error_code = error.response.get(
            "Error", {}
        ).get(
            "Code",
            "UnknownError"
        )

        logger.exception(
            "Phân tích thành công nhưng lưu dữ liệu thất bại"
        )

        result["success"] = False

        result["storage"] = {
            "saved": False,
            "error": error_code,
            "message": "Không thể lưu kết quả quét"
        }

        return response(500, result)

    logger.info(
        "Kết quả phân tích: %s",
        json.dumps({
            "scan_id": scan_id,
            "scan_status": analysis["scan_status"],
            "security_score": analysis["security_score"],
            "total_findings": analysis["total_findings"],
            "severity_counts": analysis["severity_counts"],
            "saved": True
        }, ensure_ascii=False)
    )

    return response(200, result)


# ==================================================
# 5. TRUY VẤN LỊCH SỬ QUÉT
# ==================================================

def handle_history(event, started_at):

    limit = event.get("limit", 20)
    cursor = event.get("cursor")

    if isinstance(limit, bool) or not isinstance(limit, int):
        raise ValueError(
            "limit phải là số nguyên"
        )

    if not 1 <= limit <= 100:
        raise ValueError(
            "limit phải nằm trong khoảng từ 1 đến 100"
        )

    if cursor is not None:

        if not isinstance(cursor, str) or not cursor:
            raise ValueError(
                "cursor không hợp lệ"
            )

    history = repository.get_history(
        limit=limit,
        cursor=cursor
    )

    result = base_result("history")

    result["source"] = "AWS_DYNAMODB"
    result["data"] = history

    logger.info(
        "Đã truy vấn %s kết quả lịch sử",
        history["count"]
    )

    return response(
        200,
        complete_result(result, started_at)
    )


# ==================================================
# 6. TRUY VẤN CHI TIẾT
# ==================================================

def handle_detail(event, started_at):

    scan_key = event.get("scan_key")

    if not isinstance(scan_key, str) or not scan_key:
        raise ValueError(
            "Thiếu hoặc sai khóa scan_key"
        )

    item = repository.get_detail(scan_key)

    if item is None:

        return response(404, {
            "success": False,
            "message": "Không tìm thấy kết quả quét"
        })

    result = base_result("detail")

    result["source"] = "AWS_DYNAMODB"
    result["data"] = item

    logger.info(
        "Đã truy vấn chi tiết lần quét: %s",
        item["scan_id"]
    )

    return response(
        200,
        complete_result(result, started_at)
    )


# ==================================================
# 7. TRUY VẤN KẾT QUẢ GẦN NHẤT
# ==================================================

def handle_latest(started_at):

    item = repository.get_latest()

    result = base_result("latest")

    result["source"] = "AWS_DYNAMODB"
    result["data"] = item

    if item is None:

        result["message"] = "Chưa có kết quả quét"

    else:

        result["message"] = (
            "Đã lấy kết quả quét gần nhất"
        )

    return response(
        200,
        complete_result(result, started_at)
    )


# ==================================================
# 8. ĐIỀU PHỐI NGHIỆP VỤ
# ==================================================

def dispatch_action(action, payload, started_at):

    if action == "inventory":
        return handle_inventory(started_at)

    if action == "scan":
        return handle_scan(started_at)

    if action == "history":
        return handle_history(payload, started_at)

    if action == "detail":
        return handle_detail(payload, started_at)

    if action == "latest":
        return handle_latest(started_at)

    raise ValueError(
        "Chức năng không được hỗ trợ"
    )


# ==================================================
# 9. LAMBDA HANDLER - XÁC THỰC VÀ PHÂN QUYỀN
# ==================================================

def lambda_handler(event, context):

    started_at = datetime.now(timezone.utc)

    try:

        if not isinstance(event, dict):
            raise ValueError(
                "Dữ liệu yêu cầu không hợp lệ"
            )

        # Chỉ chấp nhận sự kiện HTTP API v2.0.
        # Không cho phép bỏ qua RBAC bằng action trực tiếp.

        if (
            event.get("version") != "2.0"
            or "requestContext" not in event
        ):
            raise AuthorizationError(
                401,
                "Yêu cầu phải đi qua API được xác thực"
            )

        payload = parse_http_request(event)

        action = payload.get("action")

        if (
            not isinstance(action, str)
            or action not in SUPPORTED_ACTIONS
        ):
            return response(400, {
                "success": False,
                "message": "Chức năng không được hỗ trợ",
                "supported_actions": sorted(
                    SUPPORTED_ACTIONS
                )
            })

        # Kiểm tra quyền trước khi truy cập IAM hoặc DynamoDB.

        identity = authorize(event, action)

        logger.info(
            "Cho phép truy cập: %s",
            json.dumps({
                "user_id": identity["user_id"],
                "role": identity["role"],
                "action": action
            }, ensure_ascii=False)
        )

        return dispatch_action(
            action,
            payload,
            started_at
        )

    except AuthorizationError as error:

        logger.warning(
            "Từ chối yêu cầu: %s",
            error.message
        )

        return response(error.status_code, {
            "success": False,
            "service": SERVICE_NAME,
            "version": VERSION,
            "message": error.message
        })

    except ValueError as error:

        return response(400, {
            "success": False,
            "message": str(error)
        })

    except ClientError as error:

        error_code = error.response.get(
            "Error", {}
        ).get(
            "Code",
            "UnknownError"
        )

        logger.exception(
            "Lỗi truy vấn dịch vụ AWS: %s",
            error_code
        )

        return response(500, {
            "success": False,
            "service": SERVICE_NAME,
            "version": VERSION,
            "message": "Không thể truy vấn dịch vụ AWS"
        })

    except Exception:

        logger.exception(
            "Lỗi xử lý hệ thống"
        )

        return response(500, {
            "success": False,
            "service": SERVICE_NAME,
            "version": VERSION,
            "message": "Đã xảy ra lỗi trong quá trình xử lý"
        })
