terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }

  backend "s3" {
    bucket       = "patchpilot-tfstate-084828557858"
    key          = "vuln-autofix/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true # S3-native locking, no DynamoDB table needed
  }
}