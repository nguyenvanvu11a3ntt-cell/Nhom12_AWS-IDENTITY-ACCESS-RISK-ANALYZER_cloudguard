"""Reject self-service sign-ups that reuse an email in this user pool.

Attach this handler to the Cognito user pool's Pre sign-up trigger. The Lambda
execution role needs cognito-idp:ListUsers on this user pool only.
"""

import boto3


cognito = boto3.client("cognito-idp")


def lambda_handler(event, context):
    # This rule is for the app's public SignUp API. Leave administrator-created
    # and external-provider users to their existing workflows.
    if event.get("triggerSource") != "PreSignUp_SignUp":
        return event

    email = (event.get("request", {}).get("userAttributes", {}).get("email") or "").strip()
    user_pool_id = event.get("userPoolId")
    if not email or not user_pool_id:
        # Let Cognito validate missing attributes and malformed trigger events.
        return event

    # Cognito ListUsers supports an exact email filter. Escape quotes and
    # backslashes because email is interpolated into the filter expression.
    escaped_email = email.replace("\\", "\\\\").replace('"', '\\"')
    result = cognito.list_users(
        UserPoolId=user_pool_id,
        Filter=f'email = "{escaped_email}"',
        Limit=60,
    )

    normalized_email = email.casefold()
    duplicate_found = any(
        any(
            attribute.get("Name") == "email"
            and attribute.get("Value", "").strip().casefold() == normalized_email
            for attribute in user.get("Attributes", [])
        )
        for user in result.get("Users", [])
    )

    if duplicate_found:
        raise Exception("EMAIL_ALREADY_REGISTERED")

    # Keep Cognito's normal confirmation-code flow unchanged for new emails.
    return event
