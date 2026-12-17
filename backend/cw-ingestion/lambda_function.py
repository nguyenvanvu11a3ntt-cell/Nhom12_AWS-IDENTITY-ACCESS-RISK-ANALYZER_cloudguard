
import base64
import json
import re
import uuid
from datetime import datetime, timezone

import boto3
from botocore.config import Config


# ==================================================
# 1. CAU HINH HE THONG
# ==================================================

SERVICE_NAME = "CloudGuard-CW-Ingestion"
SERVICE_VERSION = "1.0.0"

REGION = "ap-southeast-2"
METRIC_NAMESPACE = "CloudGuard/Monitoring"

ADMIN_GROUP = "CloudGuard-Admins"
AUDITOR_GROUP = "CloudGuard-Auditors"

MAX_BODY_BYTES = 8192
MAX_DURATION_MS = 3600000

SUPPORTED_EVENTS = {
    "app_started",
    "scan_started",
    "scan_completed",
    "scan_failed",
    "alert_read",
    "client_error",
}

ADMIN_ONLY_EVENTS = {
    "scan_started",
    "scan_completed",
    "scan_failed",
}

METADATA_FIELDS = {
    "app_started": {
        "authProvider", "region"
    },
    "scan_started": {
        "source"
    },
    "scan_completed": {
        "scanId",
        "scanStatus",
        "securityScore",
        "findingsCount",
        "storageSaved",
    },
    "scan_failed": {
        "errorType",
        "httpStatus",
        "scanId",
        "scanStatus",
    },
    "alert_read": {
        "ruleId", "severity"
    },
    "client_error": {
        "errorType"
    },
}

cloudwatch = boto3.client(
    "cloudwatch",
    region_name=REGION,
    config=Config(
        connect_timeout=1,
        read_timeout=2,
        retries={"total_max_attempts": 1},
    ),
)


# ==================================================
# 2. HAM HO TRO
# ==================================================

def utc_now():
    return datetime.now(timezone.utc).isoformat()


def write_log(level, message, **fields):
    record = {
        "timestamp": utc_now(),
        "level": level,
        "service": SERVICE_NAME,
        "version": SERVICE_VERSION,
        "message": message,
        **fields,
    }

    print(json.dumps(
        record,
        ensure_ascii=False,
        allow_nan=False,
        separators=(",", ":"),
    ))


def response(status_code, success, message, request_id):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Cache-Control": "no-store",
        },
        "body": json.dumps({
            "success": success,
            "service": SERVICE_NAME,
            "version": SERVICE_VERSION,
            "message": message,
            "requestId": request_id,
            "timestamp": utc_now(),
        }, ensure_ascii=False),
    }


# ==================================================
# 3. XAC THUC VA PHAN QUYEN
# ==================================================

def extract_groups(raw_groups):
    if isinstance(raw_groups, list):
        return {
            item for item in raw_groups
            if isinstance(item, str)
        }

    if not isinstance(raw_groups, str):
        return set()

    try:
        parsed = json.loads(raw_groups)

        if isinstance(parsed, list):
            return {
                item for item in parsed
                if isinstance(item, str)
            }
    except (ValueError, TypeError):
        pass

    return {
        item.strip().strip("'\"")
        for item in raw_groups.strip("[]").split(",")
        if item.strip()
    }


def get_user_role(event):
    claims = (
        event.get("requestContext", {})
        .get("authorizer", {})
        .get("jwt", {})
        .get("claims", {})
    )

    if not isinstance(claims, dict):
        return None, 401

    if claims.get("token_use") != "access":
        return None, 401

    if not claims.get("sub"):
        return None, 401

    groups = extract_groups(
        claims.get("cognito:groups", [])
    )

    if ADMIN_GROUP in groups:
        return "ADMIN", 200

    if AUDITOR_GROUP in groups:
        return "AUDITOR", 200

    return None, 403


# ==================================================
# 4. KIEM TRA REQUEST BODY
# ==================================================

def reject_json_constant(value):
    raise ValueError("Invalid JSON constant")


def parse_body(event):
    raw_body = event.get("body")

    if not isinstance(raw_body, str):
        raise ValueError("Request body is required")

    if len(raw_body.encode("utf-8")) > MAX_BODY_BYTES * 2:
        raise ValueError("Request body too large")

    if event.get("isBase64Encoded") is True:
        raw_body = base64.b64decode(
            raw_body,
            validate=True,
        ).decode("utf-8")

    if len(raw_body.encode("utf-8")) > MAX_BODY_BYTES:
        raise ValueError("Request body too large")

    payload = json.loads(
        raw_body,
        parse_constant=reject_json_constant,
    )

    if not isinstance(payload, dict):
        raise ValueError("JSON object is required")

    return payload


def validate_timestamp(value):
    if not isinstance(value, str) or len(value) > 40:
        raise ValueError("Invalid timestamp")

    parsed = datetime.fromisoformat(
        value.replace("Z", "+00:00")
    )

    if parsed.tzinfo is None:
        raise ValueError("Timezone is required")

    return parsed.astimezone(timezone.utc).isoformat()


# ==================================================
# 5. LOC VA KIEM TRA METADATA
# ==================================================

def sanitize_metadata(event_name, metadata):
    if not isinstance(metadata, dict):
        raise ValueError("Invalid metadata")

    clean = {}
    allowed_fields = METADATA_FIELDS[event_name]

    for key in allowed_fields:
        if key not in metadata:
            continue

        value = metadata[key]

        if key == "scanId":
            if not isinstance(value, str):
                raise ValueError("Invalid scanId")

            clean[key] = str(uuid.UUID(value))

        elif key == "scanStatus":
            if value not in {"COMPLETED", "PARTIAL"}:
                raise ValueError("Invalid scanStatus")

            clean[key] = value

        elif key == "securityScore":
            if value is not None and (
                type(value) not in (int, float)
                or not 0 <= value <= 100
            ):
                raise ValueError("Invalid securityScore")

            clean[key] = value

        elif key == "findingsCount":
            if type(value) is not int or value < 0:
                raise ValueError("Invalid findingsCount")

            clean[key] = value

        elif key == "storageSaved":
            if type(value) is not bool:
                raise ValueError("Invalid storageSaved")

            clean[key] = value

        elif key == "httpStatus":
            if value is not None and (
                type(value) is not int
                or not 100 <= value <= 599
            ):
                raise ValueError("Invalid httpStatus")

            clean[key] = value

        elif key == "severity":
            if value not in {
                "CRITICAL", "HIGH", "MEDIUM", "LOW"
            }:
                raise ValueError("Invalid severity")

            clean[key] = value

        elif key == "ruleId":
            if not isinstance(value, str) or not re.fullmatch(
                r"R[0-9]{2,4}", value
            ):
                raise ValueError("Invalid ruleId")

            clean[key] = value

        elif key == "authProvider":
            if value != "cognito":
                raise ValueError("Invalid authProvider")

            clean[key] = value

        elif key == "region":
            if value != REGION:
                raise ValueError("Invalid region")

            clean[key] = value

        elif key == "source":
            if value != "scanner_api":
                raise ValueError("Invalid metadata source")

            clean[key] = value

        elif key == "errorType":
            if not isinstance(value, str) or not re.fullmatch(
                r"[A-Za-z0-9_.-]{1,80}", value
            ):
                raise ValueError("Invalid errorType")

            clean[key] = value

    return clean


# ==================================================
# 6. KIEM TRA TELEMETRY EVENT
# ==================================================

def validate_payload(payload):
    event_name = payload.get("eventName")
    status = payload.get("status")
    source = payload.get("source")

    if not isinstance(event_name, str):
        raise ValueError("Invalid eventName")

    if event_name not in SUPPORTED_EVENTS:
        raise ValueError("Unsupported eventName")

    if status not in ("success", "error"):
        raise ValueError("Invalid status")

    if source != "android":
        raise ValueError("Invalid source")

    client_timestamp = validate_timestamp(
        payload.get("timestamp")
    )

    metadata = sanitize_metadata(
        event_name,
        payload.get("metadata", {}),
    )

    duration_ms = payload.get("durationMs")

    if duration_ms is not None:
        if (
            type(duration_ms) is not int
            or not 0 <= duration_ms <= MAX_DURATION_MS
        ):
            raise ValueError("Invalid durationMs")

    if event_name == "scan_completed":
        required = {
            "scanId",
            "scanStatus",
            "securityScore",
            "findingsCount",
            "storageSaved",
        }

        if not required.issubset(metadata):
            raise ValueError("Missing scan result metadata")

        if metadata["storageSaved"] is not True:
            raise ValueError("Storage is not confirmed")

        if (
            metadata["scanStatus"] == "PARTIAL"
            and metadata["securityScore"] is not None
        ):
            raise ValueError("Partial scan score must be null")

        if (
            metadata["scanStatus"] == "COMPLETED"
            and metadata["securityScore"] is None
        ):
            raise ValueError("Completed scan score is required")

    # Phan loai theo eventName, khong tin status tu client.
    normalized_status = (
        "error"
        if event_name in {"scan_failed", "client_error"}
        else "success"
    )

    return {
        "eventName": event_name,
        "status": normalized_status,
        "source": source,
        "clientTimestamp": client_timestamp,
        "metadata": metadata,
        "durationMs": duration_ms,
    }


# ==================================================
# 7. CLOUDWATCH METRICS
# ==================================================

def publish_metrics(event_name):
    # Giai doan hien tai chi su dung metric da co.
    # Khong tao them Custom Metrics khong can thiet.

    if event_name != "scan_failed":
        return []

    cloudwatch.put_metric_data(
        Namespace=METRIC_NAMESPACE,
        MetricData=[
            {
                "MetricName": "ScanFailedCount",
                "Value": 1,
                "Unit": "Count",
            }
        ],
    )

    return ["ScanFailedCount"]


# ==================================================
# 8. LAMBDA HANDLER
# ==================================================

def lambda_handler(event, context):
    request_id = getattr(
        context,
        "aws_request_id",
        "unknown",
    )

    try:
        if not isinstance(event, dict):
            return response(
                400, False,
                "Invalid request",
                request_id,
            )

        if event.get("version") != "2.0":
            return response(
                400, False,
                "Unsupported API payload version",
                request_id,
            )

        method = (
            event.get("requestContext", {})
            .get("http", {})
            .get("method")
        )

        if method != "POST":
            return response(
                405, False,
                "Method not allowed",
                request_id,
            )

        role, auth_status = get_user_role(event)

        if auth_status != 200:
            write_log(
                "WARNING",
                "Telemetry authorization rejected",
                requestId=request_id,
                httpStatus=auth_status,
            )

            return response(
                auth_status,
                False,
                "Unauthorized" if auth_status == 401
                else "Forbidden",
                request_id,
            )

        try:
            payload = parse_body(event)
            telemetry = validate_payload(payload)

        except (ValueError, TypeError, UnicodeError):
            write_log(
                "WARNING",
                "Invalid telemetry payload",
                requestId=request_id,
                role=role,
            )

            return response(
                400, False,
                "Invalid telemetry payload",
                request_id,
            )

        event_name = telemetry["eventName"]

        if event_name in ADMIN_ONLY_EVENTS and role != "ADMIN":
            write_log(
                "WARNING",
                "Telemetry event forbidden",
                requestId=request_id,
                role=role,
                eventName=event_name,
            )

            return response(
                403, False,
                "Forbidden telemetry event",
                request_id,
            )

        # Ghi log su kien da duoc kiem tra.
        level = (
            "ERROR"
            if telemetry["status"] == "error"
            else "INFO"
        )

        write_log(
            level,
            "Telemetry received",
            requestId=request_id,
            role=role,
            reportedBy="CLIENT",
            **telemetry,
        )

        # Gui metric va chi tra 2xx khi xu ly thanh cong.
        published_metrics = publish_metrics(event_name)

        write_log(
            "INFO",
            "Telemetry processed successfully",
            requestId=request_id,
            eventName=event_name,
            publishedMetrics=published_metrics,
        )

        return response(
            200,
            True,
            "Telemetry accepted",
            request_id,
        )

    except Exception as error:
        # Khong ghi raw event, token hoac stack trace.
        write_log(
            "ERROR",
            "Telemetry processing failed",
            requestId=request_id,
            errorType=type(error).__name__,
        )

        return response(
            500,
            False,
            "Telemetry processing failed",
            request_id,
        )
