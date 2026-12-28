variable "aws_region" {
  description = "AWS region for Target Earth resources (colocated with Element 84 Sentinel-2 buckets)."
  type        = string
  default     = "us-west-2"
}

variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for Terraform remote state (3-63 lowercase letters, numbers, or hyphens)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.state_bucket_name))
    error_message = "state_bucket_name must be 3-63 characters using only lowercase letters, numbers, and hyphens, starting and ending with a letter or number."
  }
}

variable "alert_email" {
  description = "Email address subscribed to AWS Budget SNS cost alerts. Note: Terraform still stores sensitive variables in .tfstate."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be a valid email address."
  }
}

variable "monthly_budget_usd" {
  description = "Monthly AWS cost budget limit in USD."
  type        = string
  default     = "3"
}

variable "github_app_repo" {
  description = "GitHub repository (owner/repo) for the application repository."
  type        = string
  default     = "viniciusramos11/target-earth"
}

variable "github_infra_repo" {
  description = "GitHub repository (owner/repo) for the infrastructure repository."
  type        = string
  default     = "viniciusramos11/target-earth-infra"
}
