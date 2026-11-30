# Turn on Amazon Inspector for container images in ECR.
# (data.aws_caller_identity.current is already defined in main.tf, so it's reused here.)
resource "aws_inspector2_enabler" "ecr" {
  account_ids    = [data.aws_caller_identity.current.account_id]
  resource_types = ["ECR"]
}

# Switch ECR from basic scanning to Inspector's enhanced, continuous scanning
resource "aws_ecr_registry_scanning_configuration" "this" {
  scan_type = "ENHANCED"

  rule {
    scan_frequency = "CONTINUOUS_SCAN"

    repository_filter {
      filter      = "vuln-demo" # only your one repo, to keep costs low
      filter_type = "WILDCARD"
    }
  }
}
