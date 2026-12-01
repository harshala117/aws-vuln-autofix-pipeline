"""Auto-fix: read Amazon Inspector findings for the deployed image and update the base image.

Run by .github/workflows/autofix.yml (or locally for testing).

What it does:
  1. Asks Inspector for ACTIVE HIGH/CRITICAL findings on the image tagged with GITHUB_SHA.
  2. Keeps only findings that have a fix (fixAvailable == YES) in OS packages.
  3. Pins the Dockerfile's FROM line to the newest digest of the same base image line.
  4. Writes a PR description to SUMMARY_PATH and sets changed=true for the workflow.
If nothing needs fixing, or the newest base image is already in use, it changes nothing.
"""
import os
import re
import subprocess
from datetime import timezone
from pathlib import Path

import boto3

REPO_NAME = "vuln-demo"                     # ECR repository Inspector scans
BASE_IMAGE = "python:3.11-slim-bookworm"    # same Python line and Debian release as today
DOCKERFILE = Path("Dockerfile")
FROM_LINE = re.compile(r"^FROM\s+(\S+)", re.MULTILINE)
SEVERITY_ORDER = {"CRITICAL": 0, "HIGH": 1}


def get_findings(image_tag):
    """All ACTIVE HIGH/CRITICAL findings for one image tag (handles paging)."""
    client = boto3.client("inspector2")
    criteria = {
        "ecrImageRepositoryName": [{"comparison": "EQUALS", "value": REPO_NAME}],
        "ecrImageTags": [{"comparison": "EQUALS", "value": image_tag}],
        "findingStatus": [{"comparison": "EQUALS", "value": "ACTIVE"}],
        "severity": [
            {"comparison": "EQUALS", "value": "HIGH"},
            {"comparison": "EQUALS", "value": "CRITICAL"},
        ],
    }
    findings = []
    for page in client.get_paginator("list_findings").paginate(filterCriteria=criteria):
        findings.extend(page["findings"])
    return findings


def is_fixable_os_finding(finding):
    """True if a fix exists and the vulnerable package comes from the OS (the base image)."""
    if finding.get("fixAvailable") != "YES":
        return False
    packages = finding.get("packageVulnerabilityDetails", {}).get("vulnerablePackages", [])
    return any(p.get("packageManager") == "OS" for p in packages)


def newest_base_digest():
    """Pull the base image tag and return its current digest, e.g. sha256:abc..."""
    subprocess.run(["docker", "pull", "--quiet", BASE_IMAGE], check=True)
    repo_digest = subprocess.run(
        ["docker", "inspect", "--format", "{{index .RepoDigests 0}}", BASE_IMAGE],
        check=True, capture_output=True, text=True,
    ).stdout.strip()                                   # python@sha256:abc...
    return repo_digest.split("@", 1)[1]


def write_summary(path, findings, old_from, new_from):
    """PR description: what changed, and every finding it should fix."""
    lines = [
        "## Automated fix: update the base image",
        "",
        f"Amazon Inspector reported **{len(findings)}** fixable HIGH/CRITICAL findings "
        "in OS packages of the deployed image. This PR moves the Dockerfile to the newest "
        "digest of the same base image line.",
        "",
        f"- Old base image: `{old_from}`",
        f"- New base image: `{new_from}`",
        "",
        "| Vulnerability | Severity | Package | Installed | Fixed in | First seen (UTC) |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    ordered = sorted(findings, key=lambda f: (SEVERITY_ORDER.get(f["severity"], 9), f["title"]))
    for f in ordered:
        details = f["packageVulnerabilityDetails"]
        pkg = details["vulnerablePackages"][0]
        first_seen = f["firstObservedAt"].astimezone(timezone.utc).strftime("%Y-%m-%d %H:%M")
        lines.append(
            f"| {details['vulnerabilityId']} | {f['severity']} | {pkg['name']} "
            f"| {pkg.get('version', '')} | {pkg.get('fixedInVersion', '')} | {first_seen} |"
        )
    lines += [
        "",
        "### Before merging",
        "- [ ] CI passes (tests, build, Trivy)",
        "- [ ] Staging looks healthy after the merge, then approve production",
        "",
        "_Opened automatically by `scripts/autofix.py`._",
    ]
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def set_output(name, value):
    """Pass a value to later workflow steps (does nothing when run locally)."""
    output_file = os.environ.get("GITHUB_OUTPUT")
    if output_file:
        with open(output_file, "a", encoding="utf-8") as fh:
            fh.write(f"{name}={value}\n")
    print(f"{name}={value}")


def main():
    image_tag = os.environ["GITHUB_SHA"]
    summary_path = Path(os.environ.get("SUMMARY_PATH", "fix-summary.md"))

    findings = get_findings(image_tag)
    fixable = [f for f in findings if is_fixable_os_finding(f)]
    print(f"{REPO_NAME}:{image_tag[:12]} has {len(findings)} HIGH/CRITICAL findings, "
          f"{len(fixable)} fixable in OS packages")
    if not fixable:
        print("Nothing to fix.")
        set_output("changed", "false")
        return

    # Read and write bytes so Windows/Linux line endings stay exactly as they are
    text = DOCKERFILE.read_bytes().decode("utf-8")
    match = FROM_LINE.search(text)
    if not match:
        raise SystemExit("No FROM line found in the Dockerfile")
    old_from = match.group(1)
    new_from = f"{BASE_IMAGE}@{newest_base_digest()}"

    if old_from == new_from:
        # The newest base image still has these findings: opening a PR would change nothing
        print("Dockerfile already uses the newest base image. Nothing to change.")
        set_output("changed", "false")
        return

    new_text = text[:match.start(1)] + new_from + text[match.end(1):]
    DOCKERFILE.write_bytes(new_text.encode("utf-8"))
    write_summary(summary_path, fixable, old_from, new_from)
    print(f"Updated FROM: {old_from} -> {new_from}")
    print(f"PR description written to {summary_path}")
    set_output("changed", "true")


if __name__ == "__main__":
    main()
