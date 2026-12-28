provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "target-earth"
      Environment = "prod"
      ManagedBy   = "terraform"
    }
  }
}

variable "aws_region" {
  description = "AWS region for production Target Earth resources."
  type        = string
  default     = "us-west-2"
}

# Declared ahead of Milestone 2 (Lambda module) so environments/prod/image.auto.tfvars.json stays valid.
# Remove this ignore once the worker module consumes var.image_digest.
# tflint-ignore: terraform_unused_declarations
variable "image_digest" {
  description = "Immutable sha256 digest of the worker Lambda container image (populated by target-earth CI starting in Milestone 2)."
  type        = string
  default     = ""

  validation {
    condition     = var.image_digest == "" || can(regex("^sha256:[a-f0-9]{64}$", var.image_digest))
    error_message = "image_digest must be empty or match ^sha256:[a-f0-9]{64}$."
  }
}
