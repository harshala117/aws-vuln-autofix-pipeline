variable "project" {
  description = "Name prefix for every resource"
  type        = string
  default     = "vuln-demo"
}

variable "image_tag" {
  description = "Image tag (git commit SHA) to deploy on the first apply"
  type        = string
}

variable "my_ip_cidr" {
  description = "Your public IP with /32, e.g. 203.0.113.10/32"
  type        = string

  validation {
    condition     = can(cidrhost(var.my_ip_cidr, 0)) && endswith(var.my_ip_cidr, "/32")
    error_message = "Use your single IP with /32, e.g. 203.0.113.10/32."
  }
}

variable "vpc_cidr" {
  description = "IP range for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}
variable "github_repo" {
  description = "GitHub repo as it appears in the OIDC subject: owner@ownerId/repo@repoId"
  type        = string
  default     = "harshala117@71021730/aws-vuln-autofix-pipeline@1477297333"
}

variable "github_repository" {
  description = "GitHub repo as owner/name, for API calls (the autofix dispatch Lambda)"
  type        = string
  default     = "harshala117/aws-vuln-autofix-pipeline"
}