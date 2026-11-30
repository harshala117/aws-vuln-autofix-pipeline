output "state_bucket" {
  description = "Put this name in infra/backend.tf"
  value       = aws_s3_bucket.tfstate.bucket
}

output "ecr_repository_url" {
  description = "Tag and push your images to this URL"
  value       = aws_ecr_repository.app.repository_url
}