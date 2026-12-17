
import boto3

iam = boto3.client("iam")


def get_all_items(operation, result_key, **kwargs):
    paginator = iam.get_paginator(operation)
    items = []

    for page in paginator.paginate(**kwargs):
        items.extend(page.get(result_key, []))

    return items


def get_users():
    users = get_all_items("list_users", "Users")

    return [
        {
            "id": user["UserId"],
            "name": user["UserName"],
            "arn": user["Arn"],
            "created_at": user["CreateDate"].isoformat()
        }
        for user in users
    ]


def get_roles():
    roles = get_all_items("list_roles", "Roles")
    result = []

    for role in roles:
        path = role.get("Path", "/")

        if path.startswith("/aws-service-role/"):
            role_type = "SERVICE_LINKED"
        elif path.startswith(("/managed/", "/aws-reserved/")):
            role_type = "AWS_SYSTEM"
        else:
            role_type = "STANDARD"

        result.append({
            "id": role["RoleId"],
            "name": role["RoleName"],
            "arn": role["Arn"],
            "path": path,
            "description": role.get("Description", ""),
            "created_at": role["CreateDate"].isoformat(),
            "type": role_type
        })

    return result


def get_groups():
    groups = get_all_items("list_groups", "Groups")

    return [
        {
            "id": group["GroupId"],
            "name": group["GroupName"],
            "arn": group["Arn"],
            "created_at": group["CreateDate"].isoformat()
        }
        for group in groups
    ]


def get_policies():
    policies = get_all_items(
        "list_policies",
        "Policies",
        Scope="Local"
    )

    return [
        {
            "id": policy["PolicyId"],
            "name": policy["PolicyName"],
            "arn": policy["Arn"],
            "attachment_count": policy.get(
                "AttachmentCount", 0
            ),
            "default_version": policy.get(
                "DefaultVersionId"
            ),
            "created_at": policy["CreateDate"].isoformat()
        }
        for policy in policies
    ]


def get_inventory():
    users = get_users()
    roles = get_roles()
    groups = get_groups()
    policies = get_policies()

    summary = {
        "total_users": len(users),
        "total_roles": len(roles),
        "total_groups": len(groups),
        "total_policies": len(policies),

        "service_linked_roles": sum(
            role["type"] == "SERVICE_LINKED"
            for role in roles
        ),

        "aws_system_roles": sum(
            role["type"] == "AWS_SYSTEM"
            for role in roles
        ),

        "standard_roles": sum(
            role["type"] == "STANDARD"
            for role in roles
        )
    }

    return {
        "summary": summary,
        "users": users,
        "roles": roles,
        "groups": groups,
        "policies": policies
    }
