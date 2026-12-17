
from datetime import datetime, timezone
from botocore.exceptions import ClientError

from iam_inventory import iam, get_all_items


# Mức độ rủi ro và trọng số đề xuất của CloudGuard
RISK_WEIGHTS = {
    "CRITICAL": 25,
    "HIGH": 15,
    "MEDIUM": 8,
    "LOW": 3
}

SEVERITY_LABELS = {
    "CRITICAL": "Nghiêm trọng",
    "HIGH": "Cao",
    "MEDIUM": "Trung bình",
    "LOW": "Thấp"
}


def as_list(value):
    """Chuẩn hóa dữ liệu thành danh sách."""
    if value is None:
        return []

    return value if isinstance(value, list) else [value]


def age_days(value):
    """Tính số ngày kể từ thời điểm được cung cấp."""
    return (datetime.now(timezone.utc) - value).days


class RiskAnalyzer:

    def __init__(self):
        self.findings = []
        self.errors = []
        self.checked_policies = set()

    def add_finding(
        self,
        rule_id,
        severity,
        resource_type,
        resource_name,
        title,
        description,
        recommendation,
        evidence=None
    ):
        """Ghi nhận một phát hiện bảo mật."""

        self.findings.append({
            "rule_id": rule_id,
            "severity": severity,
            "severity_label": SEVERITY_LABELS[severity],
            "resource_type": resource_type,
            "resource_name": resource_name,
            "title": title,
            "description": description,
            "recommendation": recommendation,
            "evidence": evidence or {}
        })

    def safe_check(self, operation, resource, callback):
        """Ghi nhận lỗi thay vì bỏ qua âm thầm."""

        try:
            callback()

        except ClientError as error:
            self.errors.append({
                "operation": operation,
                "resource": resource,
                "error": error.response.get(
                    "Error", {}
                ).get("Code", "UnknownError"),
                "message": "Không thể hoàn tất kiểm tra"
            })

    # ==========================================
    # R01, R02, R03: Kiểm tra người dùng IAM
    # ==========================================

    def check_user(self, user):
        name = user["name"]

        self.safe_check(
            "Kiểm tra MFA",
            name,
            lambda: self.check_user_mfa(name)
        )

        self.safe_check(
            "Kiểm tra khóa truy cập",
            name,
            lambda: self.check_access_keys(name)
        )

    def check_user_mfa(self, name):

        try:
            iam.get_login_profile(UserName=name)
            has_password = True

        except iam.exceptions.NoSuchEntityException:
            has_password = False

        devices = get_all_items(
            "list_mfa_devices",
            "MFADevices",
            UserName=name
        )

        if has_password and not devices:
            self.add_finding(
                "R01",
                "HIGH",
                "IAM_USER",
                name,
                "Người dùng chưa bật MFA",
                "Người dùng có mật khẩu đăng nhập "
                "nhưng chưa đăng ký thiết bị MFA.",
                "Bật xác thực đa yếu tố cho người dùng."
            )

    def check_access_keys(self, name):

        keys = get_all_items(
            "list_access_keys",
            "AccessKeyMetadata",
            UserName=name
        )

        for key in keys:

            if key["Status"] != "Active":
                continue

            key_id = key["AccessKeyId"]
            masked_key = "****" + key_id[-4:]
            days = age_days(key["CreateDate"])

            if days > 90:
                self.add_finding(
                    "R02",
                    "HIGH",
                    "IAM_USER",
                    name,
                    "Khóa truy cập đã tồn tại quá lâu",
                    f"Khóa truy cập đã hoạt động {days} ngày.",
                    "Đánh giá nhu cầu sử dụng và "
                    "luân chuyển khóa an toàn.",
                    {
                        "access_key": masked_key,
                        "age_days": days
                    }
                )

            try:
                usage = iam.get_access_key_last_used(
                    AccessKeyId=key_id
                )

                last_used = usage.get(
                    "AccessKeyLastUsed", {}
                ).get("LastUsedDate")

                unused_days = (
                    age_days(last_used)
                    if last_used else days
                )

                if unused_days > 90:
                    self.add_finding(
                        "R03",
                        "MEDIUM",
                        "IAM_USER",
                        name,
                        "Khóa truy cập lâu ngày không sử dụng",
                        f"Không ghi nhận sử dụng trong "
                        f"{unused_days} ngày.",
                        "Xác minh nhu cầu trước khi "
                        "vô hiệu hóa hoặc thu hồi khóa.",
                        {
                            "access_key": masked_key,
                            "unused_days": unused_days
                        }
                    )

            except ClientError as error:
                self.errors.append({
                    "operation": "Kiểm tra lần sử dụng khóa",
                    "resource": name,
                    "error": error.response.get(
                        "Error", {}
                    ).get("Code", "UnknownError")
                })

    # ==========================================
    # R04: Kiểm tra quyền quản trị của Role
    # ==========================================

    def check_role(self, role):

        name = role["name"]

        attached = get_all_items(
            "list_attached_role_policies",
            "AttachedPolicies",
            RoleName=name
        )

        for policy in attached:

            arn = policy["PolicyArn"]

            if arn == (
                "arn:aws:iam::aws:policy/"
                "AdministratorAccess"
            ):
                self.add_finding(
                    "R04",
                    "HIGH",
                    "IAM_ROLE",
                    name,
                    "Vai trò được gắn quyền quản trị",
                    "Vai trò được gắn chính sách "
                    "AdministratorAccess.",
                    "Xác minh nhu cầu quản trị và "
                    "áp dụng nguyên tắc quyền tối thiểu.",
                    {"policy_arn": arn}
                )

            self.safe_check(
                "Phân tích chính sách được gắn",
                arn,
                lambda: self.check_managed_policy(arn)
            )

        # Kiểm tra chính sách nội tuyến
        inline_policies = get_all_items(
            "list_role_policies",
            "PolicyNames",
            RoleName=name
        )

        for policy_name in inline_policies:

            document = iam.get_role_policy(
                RoleName=name,
                PolicyName=policy_name
            )["PolicyDocument"]

            self.check_policy_document(
                document,
                "INLINE_ROLE_POLICY",
                f"{name}/{policy_name}"
            )

        # Kiểm tra chính sách tin cậy
        details = iam.get_role(
            RoleName=name
        )["Role"]

        self.check_trust_policy(
            name,
            details.get(
                "AssumeRolePolicyDocument", {}
            )
        )

    # ==========================================
    # R05, R06: Phân tích nội dung chính sách
    # ==========================================

    def check_policy_document(
        self,
        document,
        resource_type,
        resource_name
    ):

        for index, statement in enumerate(
            as_list(document.get("Statement"))
        ):

            if statement.get("Effect") != "Allow":
                continue

            actions = as_list(
                statement.get("Action")
            )

            resources = as_list(
                statement.get("Resource")
            )

            has_condition = bool(
                statement.get("Condition")
            )

            evidence = {
                "statement_index": index,
                "actions": actions,
                "resources": resources,
                "has_condition": has_condition
            }

            if "*" in actions and "*" in resources:

                self.add_finding(
                    "R05",
                    "HIGH" if has_condition else "CRITICAL",
                    resource_type,
                    resource_name,
                    "Chính sách có phạm vi quyền rất rộng",
                    "Statement Allow chứa Action '*' "
                    "và Resource '*'. Đây là dấu hiệu "
                    "cần đánh giá quyền thực tế.",
                    "Giới hạn hành động và tài nguyên "
                    "theo nhu cầu nghiệp vụ.",
                    evidence
                )

                continue

            broad_actions = [
                action for action in actions
                if isinstance(action, str)
                and action.endswith(":*")
            ]

            if broad_actions:
                self.add_finding(
                    "R06",
                    "MEDIUM",
                    resource_type,
                    resource_name,
                    "Quyền toàn bộ dịch vụ",
                    "Chính sách cho phép toàn bộ "
                    "hành động của ít nhất một dịch vụ.",
                    "Chỉ cấp các hành động cần thiết.",
                    {
                        **evidence,
                        "broad_actions": broad_actions
                    }
                )

    def check_managed_policy(self, arn):

        if arn in self.checked_policies:
            return

        policy = iam.get_policy(
            PolicyArn=arn
        )["Policy"]

        version = iam.get_policy_version(
            PolicyArn=arn,
            VersionId=policy["DefaultVersionId"]
        )["PolicyVersion"]

        self.check_policy_document(
            version["Document"],
            "MANAGED_POLICY",
            policy["PolicyName"]
        )

        self.checked_policies.add(arn)

    # ==========================================
    # R07: Kiểm tra chính sách tin cậy
    # ==========================================

    def check_trust_policy(self, name, document):

        for statement in as_list(
            document.get("Statement")
        ):

            if statement.get("Effect") != "Allow":
                continue

            principal = statement.get("Principal")

            broad_principal = principal == "*"

            if isinstance(principal, dict):
                broad_principal = any(
                    "*" in as_list(value)
                    for value in principal.values()
                )

            if broad_principal:

                has_condition = bool(
                    statement.get("Condition")
                )

                self.add_finding(
                    "R07",
                    "MEDIUM" if has_condition else "HIGH",
                    "IAM_ROLE",
                    name,
                    "Đối tượng tin cậy có phạm vi rộng",
                    "Trust Policy chứa Principal '*'. "
                    "Cần kiểm tra các điều kiện giới hạn.",
                    "Giới hạn đối tượng được phép "
                    "đảm nhận vai trò.",
                    {
                        "principal": principal,
                        "has_condition": has_condition
                    }
                )

    # ==========================================
    # R08: Chính sách chưa được sử dụng
    # ==========================================

    def check_customer_policy(self, policy):

        name = policy["name"]

        if policy["attachment_count"] == 0:

            details = iam.get_policy(
                PolicyArn=policy["arn"]
            )["Policy"]

            boundary_count = details.get(
                "PermissionsBoundaryUsageCount", 0
            )

            if boundary_count == 0:
                self.add_finding(
                    "R08",
                    "LOW",
                    "IAM_POLICY",
                    name,
                    "Chính sách chưa được sử dụng",
                    "Chính sách chưa được gắn hoặc "
                    "sử dụng làm giới hạn quyền.",
                    "Rà soát nhu cầu trước khi xóa."
                )

        self.check_managed_policy(policy["arn"])

    # ==========================================
    # R09: Kiểm tra chính sách mật khẩu
    # ==========================================

    def check_password_policy(self):

        try:
            policy = iam.get_account_password_policy()[
                "PasswordPolicy"
            ]

        except iam.exceptions.NoSuchEntityException:

            self.add_finding(
                "R09",
                "MEDIUM",
                "AWS_ACCOUNT",
                "IAM Password Policy",
                "Chưa có chính sách mật khẩu tùy chỉnh",
                "Tài khoản đang sử dụng chính sách "
                "mật khẩu IAM mặc định.",
                "Đánh giá và thiết lập chính sách "
                "mật khẩu phù hợp nếu sử dụng IAM User."
            )

            return

        issues = []

        if policy.get("MinimumPasswordLength", 0) < 14:
            issues.append("Độ dài mật khẩu dưới 14 ký tự")

        if policy.get("PasswordReusePrevention", 0) < 24:
            issues.append(
                "Chưa ngăn tái sử dụng đủ 24 mật khẩu"
            )

        if issues:
            self.add_finding(
                "R09",
                "MEDIUM",
                "AWS_ACCOUNT",
                "IAM Password Policy",
                "Chính sách mật khẩu chưa đạt đề xuất",
                "; ".join(issues),
                "Rà soát chính sách mật khẩu "
                "theo tiêu chuẩn của tổ chức.",
                {"issues": issues}
            )

    # ==========================================
    # R10: Kiểm tra MFA của tài khoản root
    # ==========================================

    def check_root_mfa(self):

        summary = iam.get_account_summary()[
            "SummaryMap"
        ]

        root_mfa = summary.get("AccountMFAEnabled")

        if root_mfa == 0:
            self.add_finding(
                "R10",
                "CRITICAL",
                "AWS_ACCOUNT",
                "Root Account",
                "Tài khoản root chưa bật MFA",
                "AWS IAM báo cáo MFA của tài khoản "
                "root chưa được kích hoạt.",
                "Kiểm tra trạng thái thông tin xác thực "
                "root và bật MFA nếu root còn khả năng "
                "đăng nhập.",
                {"AccountMFAEnabled": root_mfa}
            )

        elif root_mfa is None:
            self.errors.append({
                "operation": "Kiểm tra MFA root",
                "resource": "Root Account",
                "message": "Không có dữ liệu xác nhận"
            })

    # ==========================================
    # Tổng hợp kết quả phân tích
    # ==========================================

    def analyze(self, inventory):

        for user in inventory["users"]:
            self.check_user(user)

        skipped_roles = []

        for role in inventory["roles"]:

            if role["type"] != "STANDARD":
                skipped_roles.append(role["name"])
                continue

            self.safe_check(
                "Phân tích vai trò",
                role["name"],
                lambda: self.check_role(role)
            )

        for policy in inventory["policies"]:
            self.safe_check(
                "Phân tích chính sách tự tạo",
                policy["name"],
                lambda: self.check_customer_policy(policy)
            )

        self.safe_check(
            "Kiểm tra chính sách mật khẩu",
            "AWS Account",
            self.check_password_policy
        )

        self.safe_check(
            "Kiểm tra MFA root",
            "AWS Account",
            self.check_root_mfa
        )

        counts = {
            level: 0 for level in RISK_WEIGHTS
        }

        for finding in self.findings:
            counts[finding["severity"]] += 1

        penalty = sum(
            counts[level] * weight
            for level, weight in RISK_WEIGHTS.items()
        )

        score = max(0, 100 - penalty)

        self.findings.sort(
            key=lambda finding: RISK_WEIGHTS[
                finding["severity"]
            ],
            reverse=True
        )

        return {
            "security_score": score,
            "score_type": "CLOUDGUARD_HEURISTIC",
            "total_findings": len(self.findings),
            "severity_counts": counts,
            "findings": self.findings,
            "scan_status": (
                "PARTIAL" if self.errors else "COMPLETED"
            ),
            "errors": self.errors,
            "coverage": {
                "users": len(inventory["users"]),
                "standard_roles": (
                    len(inventory["roles"])
                    - len(skipped_roles)
                ),
                "skipped_roles": skipped_roles,
                "groups_analyzed": False,
                "managed_policies_checked": len(
                    self.checked_policies
                )
            }
        }
