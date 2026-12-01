"""Lambda: when EventBridge sends a fixable Inspector finding, start the GitHub autofix workflow."""
import json
import os
import urllib.request

import boto3

ssm = boto3.client("ssm")


def handler(event, context):
    detail = event.get("detail", {})

    # Double-check: only fixable findings on ECR container images
    types = [r.get("type") for r in detail.get("resources", [])]
    if "AWS_ECR_CONTAINER_IMAGE" not in types or detail.get("fixAvailable") != "YES":
        print("Skipped: not a fixable ECR image finding")
        return {"skipped": True}

    # The GitHub token lives encrypted in SSM Parameter Store, never in code or Terraform state
    token = ssm.get_parameter(
        Name=os.environ["TOKEN_PARAM"], WithDecryption=True
    )["Parameter"]["Value"]

    body = json.dumps({
        "event_type": "inspector-finding",  # must match "types" in autofix.yml
        "client_payload": {
            "severity": detail.get("severity", ""),
            "title": detail.get("title", "")[:200],
        },
    }).encode()

    request = urllib.request.Request(
        f"https://api.github.com/repos/{os.environ['GITHUB_REPO']}/dispatches",
        data=body,
        method="POST",
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "vuln-autofix-lambda",
        },
    )
    with urllib.request.urlopen(request, timeout=10) as response:
        print(f"Dispatched autofix for: {detail.get('title', '')} (HTTP {response.status})")
        return {"status": response.status}  # GitHub returns 204 on success