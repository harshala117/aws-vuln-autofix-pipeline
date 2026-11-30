# infra/bootstrap/main.tf
# Run once. Uses local state (terraform.tfstate in this folder).
# Keep that state file safe and never commit it (.gitignore covers *.tfstate*).

terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Your account ID makes the bucket name globally unique without a random suffix.
data "aws_caller_identity" "current" {}

# ---------- 1. S3 bucket for Terraform state ----------

resource "aws_s3_bucket" "tfstate" {
  bucket = "patchpilot-tfstate-${data.aws_caller_identity.current.account_id}"
}

# Versioning lets you recover an older state file if one gets corrupted.
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Encrypt state at rest. State can contain resource details you don't want exposed.
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# The state bucket must never be public.
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---------- 2. ECR repository for the app image ----------

resource "aws_ecr_repository" "app" {
  name                 = "vuln-demo"
  image_tag_mutability = "IMMUTABLE" # a tag (commit SHA) can never point to a different image
  force_delete         = true        # lets terraform destroy remove it even with images inside
}

# Keep only the 10 newest images: fewer images to store and for Inspector to rescan.
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = {
        type = "expire"
      }
    }]
  })
}

# ---------- Outputs ----------

output "state_bucket" {
  description = "Put this name in infra/backend.tf"
  value       = aws_s3_bucket.tfstate.bucket
}

output "ecr_repository_url" {
  description = "Tag and push your images to this URL"
  value       = aws_ecr_repository.app.repository_url
}
