import json

ADMIN_GROUP = "CloudGuard-Admins"
AUDITOR_GROUP = "CloudGuard-Auditors"

ADMIN_ACTIONS = frozenset({
    "inventory",
    "scan",
    "history",
    "latest",
    "detail"
})

AUDITOR_ACTIONS = frozenset({
    "history",
    "latest",
    "detail"
})


class AuthorizationError(Exception):

    def __init__(self, status_code, message):
        super().__init__(message)
        self.status_code = status_code
        self.message = message


def parse_groups(raw_groups):

    if isinstance(raw_groups, list):
        return {
            group.strip()
            for group in raw_groups
            if isinstance(group, str) and group.strip()
        }

    if not isinstance(raw_groups, str):
        return set()

    raw_groups = raw_groups.strip()

    if not raw_groups:
        return set()

    if raw_groups.startswith("[") and raw_groups.endswith("]"):
        try:
            parsed = json.loads(raw_groups)

            if isinstance(parsed, list):
                return parse_groups(parsed)

        except json.JSONDecodeError:
            raw_groups = raw_groups[1:-1]

    return {
        group.strip().strip("\"'")
        for group in raw_groups.split(",")
        if group.strip()
    }


def get_identity(event):

    request_context = event.get("requestContext", {})
    authorizer = request_context.get("authorizer", {})
    jwt = authorizer.get("jwt", {})
    claims = jwt.get("claims", {})

    if not isinstance(claims, dict) or not claims:
        raise AuthorizationError(
            401,
            "Không tìm thấy thông tin xác thực hợp lệ"
        )

    if claims.get("token_use") != "access":
        raise AuthorizationError(
            401,
            "Yêu cầu sử dụng Access Token"
        )

    user_id = claims.get("sub")

    if not user_id:
        raise AuthorizationError(
            401,
            "Không xác định được người dùng"
        )

    groups = parse_groups(
        claims.get("cognito:groups", [])
    )

    if ADMIN_GROUP in groups:
        role = "ADMIN"

    elif AUDITOR_GROUP in groups:
        role = "AUDITOR"

    else:
        role = "USER"

    return {
        "user_id": user_id,
        "username": claims.get("username", user_id),
        "groups": sorted(groups),
        "role": role
    }


def authorize(event, action):

    identity = get_identity(event)

    role = identity["role"]

    if role == "ADMIN":
        allowed_actions = ADMIN_ACTIONS

    elif role == "AUDITOR":
        allowed_actions = AUDITOR_ACTIONS

    else:
        allowed_actions = frozenset()

    if action not in allowed_actions:
        raise AuthorizationError(
            403,
            "Bạn không có quyền thực hiện chức năng này"
        )

    return identity