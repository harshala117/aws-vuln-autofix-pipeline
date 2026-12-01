data "aws_caller_identity" "current" {}

# ---------- Package the Lambda code into a zip ----------
data "archive_file" "fix_trigger" {
  type        = "zip"
  source_file = "${path.module}/../lambda/fix_trigger/handler.py"
  output_path = "${path.module}/.build/fix_trigger.zip"
}

# ---------- Lambda's IAM role: write logs + read ONE parameter ----------
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "fix_trigger" {
  name               = "${var.project}-fix-trigger"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy_attachment" "fix_trigger_logs" {
  role       = aws_iam_role.fix_trigger.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "fix_trigger" {
  statement {
    sid     = "ReadGithubToken"
    actions = ["ssm:GetParameter"]
    # Built by hand on purpose: reading the parameter with a Terraform data source
    # would copy the token into Terraform state
    resources = ["arn:aws:ssm:us-east-1:${data.aws_caller_identity.current.account_id}:parameter/vuln-autofix/github-token"]
  }
}

resource "aws_iam_role_policy" "fix_trigger" {
  name   = "read-github-token"
  role   = aws_iam_role.fix_trigger.id
  policy = data.aws_iam_policy_document.fix_trigger.json
}

# ---------- The Lambda function ----------
resource "aws_cloudwatch_log_group" "fix_trigger" {
  name              = "/aws/lambda/${var.project}-fix-trigger"
  retention_in_days = 7
}

resource "aws_lambda_function" "fix_trigger" {
  function_name    = "${var.project}-fix-trigger"
  role             = aws_iam_role.fix_trigger.arn
  runtime          = "python3.12"
  handler          = "handler.handler"
  filename         = data.archive_file.fix_trigger.output_path
  source_code_hash = data.archive_file.fix_trigger.output_base64sha256 # redeploy when the code changes
  timeout          = 15

  environment {
    variables = {
      GITHUB_REPO = var.github_repo_api
      TOKEN_PARAM = "/vuln-autofix/github-token"
    }
  }

  depends_on = [aws_cloudwatch_log_group.fix_trigger, aws_iam_role_policy_attachment.fix_trigger_logs]
}

# ---------- EventBridge: only fixable HIGH/CRITICAL findings on ECR images ----------
resource "aws_cloudwatch_event_rule" "inspector_fixable" {
  name        = "${var.project}-inspector-fixable"
  description = "Fixable HIGH/CRITICAL Inspector findings on ECR images"

  event_pattern = jsonencode({
    source        = ["aws.inspector2"]
    "detail-type" = ["Inspector2 Finding"]
    detail = {
      severity     = ["HIGH", "CRITICAL"]
      status       = ["ACTIVE"]
      fixAvailable = ["YES"]
      resources    = { type = ["AWS_ECR_CONTAINER_IMAGE"] }
    }
  })
}

resource "aws_cloudwatch_event_target" "fix_trigger" {
  rule = aws_cloudwatch_event_rule.inspector_fixable.name
  arn  = aws_lambda_function.fix_trigger.arn
}

# Allow ONLY this EventBridge rule to invoke the Lambda
resource "aws_lambda_permission" "events" {
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.fix_trigger.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.inspector_fixable.arn
}