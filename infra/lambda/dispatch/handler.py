"""Forward an Amazon Inspector finding to GitHub as a repository_dispatch event.

EventBridge only invokes this for ACTIVE, fixable HIGH/CRITICAL findings in the
vuln-demo ECR repo (see the rule in infra/autofix-trigger.tf). The Lambda does no
analysis: it just starts .github/workflows/autofix.yml, which asks Inspector for
the full picture itself. The payload below is informational (shown in the run).

Uses only the standard library + boto3 (built into the Lambda runtime), so the
deployment package is this one file.
"""
import json
import os
import urllib.error
import urllib.request

import boto3

GITHUB_REPOSITORY = os.environ["GITHUB_REPOSITORY"]      # owner/repo
TOKEN_PARAMETER = os.environ["TOKEN_PARAMETER"]          # SSM SecureString name
EVENT_TYPE = "inspector-finding"                         # must match autofix.yml

ssm = boto3.client("ssm")
_token = None  # cached across warm invocations: one SSM call per container


def github_token():
    global _token
    if _token is None:
        resp = ssm.get_parameter(Name=TOKEN_PARAMETER, WithDecryption=True)
        _token = resp["Parameter"]["Value"]
    return _token


def build_payload(finding):
    """Small summary of the finding (GitHub allows at most 10 top-level keys)."""
    resource = (finding.get("resources") or [{}])[0]
    image = resource.get("details", {}).get("awsEcrContainerImage", {})
    vuln = finding.get("packageVulnerabilityDetails", {})
    return {
        "event_type": EVENT_TYPE,
        "client_payload": {
            "finding_arn": finding.get("findingArn", ""),
            "vulnerability_id": vuln.get("vulnerabilityId", ""),
            "severity": finding.get("severity", ""),
            "title": finding.get("title", ""),
            "repository": image.get("repositoryName", ""),
            "image_digest": image.get("imageHash", ""),
            "image_tags": image.get("imageTags", []),
        },
    }


def handler(event, context):
    finding = event["detail"]
    body = build_payload(finding)
    print(json.dumps({"dispatching": body["client_payload"]}))

    request = urllib.request.Request(
        f"https://api.github.com/repos/{GITHUB_REPOSITORY}/dispatches",
        data=json.dumps(body).encode("utf-8"),
        method="POST",
        headers={
            "Authorization": f"Bearer {github_token()}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "vuln-demo-autofix-dispatch",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=10) as resp:
            print(f"GitHub accepted the dispatch: HTTP {resp.status}")  # 204 expected
    except urllib.error.HTTPError as err:
        # Raising makes Lambda retry the async event (see maximum_retry_attempts)
        detail = err.read().decode("utf-8", "replace")[:500]
        raise RuntimeError(f"GitHub dispatch failed: HTTP {err.code}: {detail}") from err

    return {"dispatched": True}
