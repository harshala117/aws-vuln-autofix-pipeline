# PatchPilot — Automated AWS Vulnerability Remediation Pipeline

An event-driven DevSecOps platform that detects container vulnerabilities, automatically generates remediation pull requests, validates fixes through CI/CD, and deploys updated container images to AWS with human-in-the-loop production approval.

**AWS | Python | Terraform | Docker | GitHub Actions | DevSecOps**

## Project Highlights

| Metric | Result |
|---|---:|
| Critical vulnerability reduction | 100% |
| High vulnerability reduction | 84.6% |
| Overall vulnerability reduction | Approximately 80% |
| Detection to automated pull request | Approximately 65 seconds |
| Fixable findings reported in remediation PR | 87 |
| Critical findings after remediation | 0 |

Results measured during a controlled end-to-end remediation test.

## Business Problem

Organizations running containerized applications face continuous exposure to newly discovered security vulnerabilities in operating system packages and application dependencies.

Traditional vulnerability remediation often involves manually reviewing findings, identifying affected packages, updating Dockerfiles, testing changes, and coordinating deployments.

This creates several challenges:

- Increased remediation time and operational overhead.
- Security vulnerabilities remaining unresolved for extended periods.
- Repetitive manual engineering tasks.
- Inconsistent remediation and deployment practices.
- Limited traceability between vulnerability detection and resolution.

PatchPilot addresses these challenges through automated vulnerability detection, code remediation, validation, and controlled deployment.

## Solution

PatchPilot implements a closed-loop vulnerability remediation workflow that connects AWS security services with GitHub-based CI/CD automation.

The platform automatically identifies fixable HIGH and CRITICAL operating system vulnerabilities, updates the Docker base image to the latest available digest, generates a pull request with detailed vulnerability information, and validates the proposed change before deployment.

Human approval is retained for production deployment to balance automation with operational safety.

## System Architecture

![PatchPilot Architecture](docs/images/architecture.png)

### Architecture Flow

1. A code change is merged into the main branch.
2. GitHub Actions builds a Docker container image.
3. The image is pushed to Amazon Elastic Container Registry (ECR).
4. Amazon Inspector performs vulnerability scanning.
5. Amazon EventBridge routes vulnerability finding events to AWS Lambda.
6. Lambda triggers the GitHub Autofix workflow through repository dispatch.
7. A Python remediation script retrieves and filters Inspector findings.
8. The script updates the Dockerfile with the latest base-image digest.
9. GitHub Actions automatically generates or updates a remediation pull request.
10. CI validates the proposed changes through tests, container builds, and Trivy scanning.
11. Following review and merge, the updated image is deployed to Amazon ECS staging.
12. Application Load Balancer health checks validate staging.
13. A human reviewer approves production deployment.
14. Amazon Inspector scans the updated container image to measure remediation effectiveness.

## Technology Stack

| Category | Technologies |
|---|---|
| Cloud platform | Amazon Web Services |
| Programming | Python, Bash, YAML |
| Containerization | Docker |
| Container registry | Amazon ECR |
| Container orchestration | Amazon ECS |
| Vulnerability management | Amazon Inspector, Trivy |
| Event-driven automation | Amazon EventBridge, AWS Lambda |
| CI/CD | GitHub Actions |
| Infrastructure as Code | Terraform |
| Security and authentication | AWS IAM, OpenID Connect |
| Monitoring and logging | Amazon CloudWatch |
| Application | Flask, Gunicorn |
| Networking | Application Load Balancer |

## Core Features

### Automated Vulnerability Detection

Amazon Inspector scans ECR container images and identifies security vulnerabilities.

The remediation script filters findings based on:

- ACTIVE finding status.
- HIGH or CRITICAL severity.
- Available security fix.
- Operating system package classification.

Inspector API pagination is supported to retrieve findings across multiple result pages.

### Event-Driven Remediation

Amazon EventBridge and AWS Lambda connect vulnerability findings to the GitHub Autofix workflow.

The automation reduces the need for engineers to manually initiate vulnerability remediation.

### Automated Base-Image Updates

The Python remediation script retrieves the latest available digest of the configured Python base-image line.

The Dockerfile is updated using digest pinning to improve build reproducibility.

Before remediation:

```dockerfile
FROM python:3.11.5-slim-bookworm
```

After remediation:

```dockerfile
FROM python:3.11-slim-bookworm@sha256:ef56ae98435cc40d8a27020b0b32a9941515acd5840f0fba34858bb34dd362d1
```

### Automated Pull Request Generation

The remediation workflow automatically creates a pull request containing:

- Vulnerability identifiers (CVEs).
- Severity classification.
- Affected packages.
- Installed package versions.
- Available fixed versions.
- First-observed timestamps.
- Proposed Docker base-image changes.

A consistent remediation branch is used to reduce duplicate pull request creation.

### Continuous Integration

Proposed changes are validated through automated CI checks, including application tests, Docker image builds, and Trivy vulnerability scanning.

### Controlled Continuous Deployment

The deployment pipeline follows a build-once, deploy-multiple-environments approach:

- Build and publish the container image to ECR.
- Deploy the image to ECS staging.
- Wait for service stability.
- Validate load balancer target health.
- Require human approval before production deployment.
- Deploy the same image to ECS production.
- Verify production service health.

### Idempotent Remediation

The remediation script checks whether the Dockerfile already references the latest available base-image digest.

If no meaningful update is available, the script returns `changed=false` and avoids unnecessary Dockerfile modifications or pull requests.

## Security Design

| Security control | Implementation |
|---|---|
| AWS authentication | GitHub Actions OIDC |
| Credential management | No long-lived AWS access keys required by CI/CD |
| Access control | AWS IAM roles and policies |
| Container integrity | Digest-pinned base images |
| Vulnerability detection | Amazon Inspector and Trivy |
| Production protection | Manual approval gate |
| Deployment validation | ECS stability and ALB health checks |
| Container runtime | Non-root application user |
| Auditability | GitHub PR history and workflow logs |

The automation proposes changes rather than directly modifying production infrastructure without review.

## Measured Results

### Run 1 — End-to-End Vulnerability Remediation

| Severity | Before | After | Reduction |
|---|---:|---:|---:|
| Critical | 17 | 0 | 100% |
| High | 104 | 16 | 84.6% |
| Critical + High | 121 | 16 | 86.8% |
| Overall findings | Approximately 255 | 52 | Approximately 80% |

The updated container image was successfully deployed to production, and its image digest was matched against the remediated image in Amazon Inspector.

### Remediation Performance

| Metric | Duration |
|---|---|
| Detection to automated PR | Approximately 65 seconds |
| Merge to deployment trigger | 7 seconds |
| Remediation deployment workflow | 16 minutes 53 seconds |
| Detection to deployment completion | Approximately 102 minutes |

The end-to-end duration includes human review and production approval.

### Run 2 — Idempotency Validation

The remediation workflow was rerun against the updated container image.

Results:

- 16 remaining HIGH/CRITICAL findings detected.
- 2 fixable OS-package findings identified.
- Latest available base-image digest already in use.
- No Dockerfile modification required.
- Workflow returned `changed=false`.
- No unnecessary open remediation PR observed.

### Run 3 — Repeated Event Handling

Three simulated Inspector repository dispatch events were submitted to GitHub.

Results:

- 2 successful workflow executions.
- 1 cancelled execution.
- 0 failed executions.
- No unnecessary open remediation PR observed.

The results were consistent with GitHub Actions concurrency behavior.

Detailed validation records: [Remediation Fix Log](docs/fix-log.md)

## Repository Structure

```text
aws-vuln-autofix-pipeline/
├── .github/
│   └── workflows/
│       ├── autofix.yml
│       ├── ci.yml
│       └── deploy.yml
├── app/
├── docs/
│   ├── images/
│   │   └── architecture.png
│   └── fix-log.md
├── infra/
├── scripts/
│   └── autofix.py
├── Dockerfile
└── README.md
```

## Project Demo

The demonstration covers:

1. Original container vulnerability findings in Amazon Inspector.
2. Automatic vulnerability-triggered GitHub workflow.
3. Automated remediation pull request.
4. Dockerfile changes and successful CI validation.
5. Production approval and deployment.
6. Before-and-after vulnerability comparison.

Demo video: Coming soon.

## Engineering Challenges and Lessons Learned

- Handling bursts of vulnerability events without unnecessary remediation changes.
- Maintaining reproducible builds through container digest pinning.
- Separating automated remediation from production approval.
- Implementing secure AWS authentication through OIDC.
- Validating successful remediation using deployed container image digests.
- Distinguishing vulnerability reduction from complete vulnerability elimination.
- Understanding the limitations of base-image-only remediation.

## Current Limitations

- Base-image updates do not resolve every operating system or application dependency vulnerability.
- The current remediation script uses the GitHub commit SHA to identify the scanned image rather than extracting the image identity directly from the Inspector event.
- Workflow concurrency can cancel pending runs and does not guarantee processing of every event.
- Documentation-only merges currently trigger deployment workflows.
- Measured vulnerability reduction represents one controlled end-to-end remediation run.

## Future Enhancements

- Event-specific container image targeting.
- Durable event processing and deduplication.
- Automated application dependency remediation.
- Documentation-aware deployment triggers.
- Automated before-and-after vulnerability reporting.
- Remediation performance dashboards.
- AI-assisted vulnerability prioritization and remediation recommendations.

## Author

**Harshala Pawar**

AWS Certified Solutions Architect – Associate

Interests: Cloud Engineering, DevSecOps, Software Engineering, Cloud Automation, and AI-powered Infrastructure.

## Disclaimer

This project was developed as a hands-on cloud engineering and DevSecOps portfolio project using a controlled AWS demonstration environment. Results are specific to the tested container images and vulnerability findings.
