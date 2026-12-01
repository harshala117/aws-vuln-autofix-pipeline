# Part 2: Inspector finding ─► EventBridge rule ─► Lambda ─► GitHub repository_dispatch ─► autofix.yml

# ---------- 1. GitHub token (value set by hand, never in Terraform state) ----------

# Terraform only creates the parameter with a placeholder. Put the real token in with:
#   aws ssm put-parameter --name /vuln-demo/github-dispatch-token --type SecureString --overwrite --value <token>
# Token: fine-grained PAT for this one repo with "Contents: Read and write"
# (that is the permission POST /repos/{owner}/{repo}/dispatches needs).
resource "aws_ssm_parameter" "github_token" {
  name  = "/${var.project}/github-dispatch-token"
  type  = "SecureString" # encrypted with the AWS managed aws/ssm key
  value = "REPLACE_ME"

  lifecycle {
    ignore_changes = [value] # don't overwrite the real token on later applies
  }
}

# ---------- 2. Lambda that calls the GitHub API ----------

data "archive_file" "dispatch" {
  type        = "zip"
  source_dir  = "${path.module}/lambda/dispatch"
  output_path = "${path.module}/build/dispatch.zip"
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "dispatch" {
  name               = "${var.project}-autofix-dispatch"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# Only: read the one token parameter, write to its own log group
data "aws_iam_policy_document" "dispatch" {
  statement {
    sid       = "ReadGithubToken"
    actions   = ["ssm:GetParameter"]
    resources = [aws_ssm_parameter.github_token.arn]
  }

  statement {
    sid       = "WriteLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.dispatch.arn}:*"]
  }
}

resource "aws_iam_role_policy" "dispatch" {
  name   = "autofix-dispatch"
  role   = aws_iam_role.dispatch.id
  policy = data.aws_iam_policy_document.dispatch.json
}

# Created by Terraform (not by Lambda on first run) so logs expire instead of piling up
resource "aws_cloudwatch_log_group" "dispatch" {
  name              = "/aws/lambda/${var.project}-autofix-dispatch"
  retention_in_days = 14
}

resource "aws_lambda_function" "dispatch" {
  function_name    = "${var.project}-autofix-dispatch"
  role             = aws_iam_role.dispatch.arn
  runtime          = "python3.13"
  handler          = "handler.handler"
  filename         = data.archive_file.dispatch.output_path
  source_code_hash = data.archive_file.dispatch.output_base64sha256
  timeout          = 15
  memory_size      = 128

  environment {
    variables = {
      GITHUB_REPOSITORY = var.github_repository
      TOKEN_PARAMETER   = aws_ssm_parameter.github_token.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.dispatch, aws_iam_role_policy.dispatch]
}

# EventBridge invokes Lambda asynchronously: retry a failed GitHub call twice, drop events older than 1 hour
resource "aws_lambda_function_event_invoke_config" "dispatch" {
  function_name                = aws_lambda_function.dispatch.function_name
  maximum_retry_attempts       = 2
  maximum_event_age_in_seconds = 3600
}

# ---------- 3. EventBridge rule: only the findings autofix can act on ----------

resource "aws_cloudwatch_event_rule" "inspector_finding" {
  name        = "${var.project}-inspector-fixable-finding"
  description = "ACTIVE, fixable HIGH/CRITICAL Inspector findings in the ${var.project} ECR repo"

  event_pattern = jsonencode({
    source        = ["aws.inspector2"]
    "detail-type" = ["Inspector2 Finding"]
    detail = {
      status       = ["ACTIVE"]
      severity     = ["HIGH", "CRITICAL"]
      fixAvailable = ["YES"]
      resources = {
        details = {
          awsEcrContainerImage = {
            repositoryName = [var.project]
          }
        }
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "dispatch" {
  rule = aws_cloudwatch_event_rule.inspector_finding.name
  arn  = aws_lambda_function.dispatch.arn
}

# Allow this one rule (and nothing else) to invoke the Lambda
resource "aws_lambda_permission" "eventbridge" {
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.dispatch.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.inspector_finding.arn
}
