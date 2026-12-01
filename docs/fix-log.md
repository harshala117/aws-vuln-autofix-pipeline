# Fix log

Real runs of the auto-fix loop. Times are UTC, from Inspector and GitHub.

| Run | Date | HIGH+CRITICAL before | HIGH+CRITICAL after | Fixable before → after | First seen (Inspector) | PR opened | Live in prod | Automated part (first seen → PR) | Total time to fix |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | | | | | | | | | |
| 2 | | | | | | | | | |
| 3 | | | | | | | | | |

**Time to fix** = live in prod − first seen. It includes my review time, so the automated part is shown on its own.
## Run 1 — Automated Container Vulnerability Remediation

**Date:** December 1, 2026  
**Status:** Successful  
**AWS Region:** us-east-1  
**Repository:** vuln-demo

### Remediation timeline (UTC)

| Event | Timestamp |
|---|---|
| Initial deployment triggered | 17:08:47 |
| Vulnerability first seen | 17:09 |
| Automated fix PR created | 17:10:05 |
| Fix PR merged | 18:34:07 |
| Remediation deployment triggered | 18:34:14 |
| Deployment completed | 18:51:07 |

### Vulnerability reduction

| Severity | Before | After | Reduction |
|---|---:|---:|---:|
| Critical | 17 | 0 | 100% |
| High | 104 | 16 | 84.6% |
| Critical + High | 121 | 16 | 86.8% |
| All findings | 256 | 52 | 79.7% |

### Performance

- Detection-to-PR latency: approximately 65 seconds.
- Deployment workflow duration: 16 minutes 53 seconds.
- Detection-to-deployment duration: approximately 102 minutes, including manual review and approval.
- Fixable HIGH/CRITICAL OS-package findings reported in the PR: 87.
- Net reduction in overall findings: 204.

### Base image remediation

- Before: `python:3.11.5-slim-bookworm`
- After: `python:3.11-slim-bookworm@sha256:ef56ae98435cc40d8a27020b0b32a9941515acd5840f0fba34858bb34dd362d1`

### Validation

- Amazon Inspector vulnerability detection: Passed
- Automated GitHub PR creation: Passed
- CI validation: Passed
- ECR image build and push: Passed
- ECS staging deployment: Passed
- Production approval gate: Passed
- ECS production deployment: Passed
- Production container image digest verification: Passed
- Post-deployment vulnerability reduction: Verified

### Evidence

- Initial deployment PR: #14
- Automated remediation PR: #15
- Autofix workflow run: 46699896545
- CI workflow run: 46699942930
- Remediation deployment run: 46716289720
- Merge commit: `0ad48b52c40e9e178afe31aba72eab313fab58e1`
- Production image digest: `sha256:9e7d595d845dd230b77a146294a5052617ce0a056a6d64a0f85da388c7bea21b`

### Limitations

The remediation eliminated all Critical findings observed in the original image. However, 16 High findings and 52 total findings remain. Further remediation may require application dependency updates, additional OS-package patches, or upstream fixes.

The recorded first-seen timestamp has minute-level precision. Results represent one controlled end-to-end test, not an average across multiple runs.