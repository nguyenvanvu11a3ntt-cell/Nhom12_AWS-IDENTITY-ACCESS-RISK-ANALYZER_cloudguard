
import os
import json
import boto3

from decimal import Decimal
from boto3.dynamodb.conditions import Key


# ==========================================
# Cấu hình kết nối DynamoDB
# ==========================================

TABLE_NAME = os.environ["SCAN_HISTORY_TABLE"]
ACCOUNT_ID = os.environ["TARGET_ACCOUNT_ID"]

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(TABLE_NAME)


# ==========================================
# Chuẩn hóa kiểu dữ liệu
# ==========================================

def to_dynamodb(data):
    """Chuyển dữ liệu Python sang kiểu DynamoDB hỗ trợ."""

    return json.loads(
        json.dumps(data, ensure_ascii=False),
        parse_float=Decimal
    )


def from_dynamodb(data):
    """Chuyển dữ liệu DynamoDB sang kiểu JSON thông thường."""

    if isinstance(data, Decimal):

        if data % 1 == 0:
            return int(data)

        return float(data)

    if isinstance(data, list):
        return [
            from_dynamodb(item)
            for item in data
        ]

    if isinstance(data, dict):
        return {
            key: from_dynamodb(value)
            for key, value in data.items()
        }

    return data


# ==========================================
# Kho lưu trữ lịch sử quét
# ==========================================

class ScanRepository:

    def save_scan(self, result):
        """Lưu kết quả phân tích IAM vào DynamoDB."""

        analysis = result["analysis"]
        inventory = result["data"]

        scan_id = result["scan_id"]
        timestamp = result["timestamp"]

        # Tạo khóa sắp xếp theo thời gian
        scan_key = f"{timestamp}#{scan_id}"

        item = {
            "account_id": ACCOUNT_ID,
            "scan_key": scan_key,
            "scan_id": scan_id,
            "timestamp": timestamp,

            "service": result["service"],
            "version": result["version"],
            "source": result["source"],
            "simulated": result["simulated"],

            "security_score": analysis["security_score"],
            "score_type": analysis["score_type"],
            "total_findings": analysis["total_findings"],
            "severity_counts": analysis["severity_counts"],
            "findings": analysis["findings"],

            "scan_status": analysis["scan_status"],
            "coverage": analysis["coverage"],
            "errors": analysis["errors"],

            "inventory_summary": inventory["summary"],

            "duration_seconds": result["duration_seconds"]
        }

        # Lưu dữ liệu và ngăn ghi đè lần quét đã tồn tại
        table.put_item(
            Item=to_dynamodb(item),
            ConditionExpression=(
                "attribute_not_exists(account_id) "
                "AND attribute_not_exists(scan_key)"
            )
        )

        return {
            "saved": True,
            "table_name": TABLE_NAME,
            "account_id": ACCOUNT_ID,
            "scan_key": scan_key,
            "scan_id": scan_id
        }

    # ======================================
    # Truy vấn danh sách lịch sử quét
    # ======================================

    def get_history(self, limit=20, cursor=None):
        """Lấy lịch sử quét từ mới nhất đến cũ nhất."""

        limit = max(1, min(int(limit), 100))

        query_params = {
            "KeyConditionExpression": (
                Key("account_id").eq(ACCOUNT_ID)
            ),

            "ScanIndexForward": False,
            "Limit": limit,
            "ConsistentRead": True,

            "ProjectionExpression": (
                "account_id, scan_key, scan_id, "
                "#ts, security_score, score_type, "
                "total_findings, severity_counts, "
                "scan_status, inventory_summary, "
                "duration_seconds"
            ),

            "ExpressionAttributeNames": {
                "#ts": "timestamp"
            }
        }

        # Tiếp tục truy vấn từ trang trước
        if cursor:

            if not isinstance(cursor, str):
                raise ValueError(
                    "Khóa phân trang không hợp lệ"
                )

            query_params["ExclusiveStartKey"] = {
                "account_id": ACCOUNT_ID,
                "scan_key": cursor
            }

        result = table.query(**query_params)

        items = from_dynamodb(
            result.get("Items", [])
        )

        last_key = result.get("LastEvaluatedKey")

        return {
            "count": len(items),
            "items": items,
            "has_more": bool(last_key),
            "next_cursor": (
                last_key["scan_key"]
                if last_key else None
            )
        }

    # ======================================
    # Truy vấn chi tiết lần quét
    # ======================================

    def get_detail(self, scan_key):
        """Lấy toàn bộ thông tin của một lần quét."""

        if not isinstance(scan_key, str) or not scan_key:
            raise ValueError(
                "Mã khóa lần quét không hợp lệ"
            )

        result = table.get_item(
            Key={
                "account_id": ACCOUNT_ID,
                "scan_key": scan_key
            },
            ConsistentRead=True
        )

        item = result.get("Item")

        if item is None:
            return None

        return from_dynamodb(item)

    # ======================================
    # Truy vấn kết quả quét gần nhất
    # ======================================

    def get_latest(self):
        """Lấy kết quả phân tích gần nhất."""

        result = table.query(
            KeyConditionExpression=(
                Key("account_id").eq(ACCOUNT_ID)
            ),
            ScanIndexForward=False,
            Limit=1,
            ConsistentRead=True
        )

        items = result.get("Items", [])

        if not items:
            return None

        return from_dynamodb(items[0])
