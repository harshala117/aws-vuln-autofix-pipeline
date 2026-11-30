provider "aws" {
  region = "us-east-1"

  # Every resource gets these tags, so you can filter costs by project later
  default_tags {
    tags = {
      Project   = "patchpilot"
      ManagedBy = "terraform"
    }
  }
}