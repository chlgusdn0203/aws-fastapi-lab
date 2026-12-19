variable "aws_account_id" {
  description = "Account approved for this workload. Blocks plans against the wrong account."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Provide a 12-digit AWS account ID."
  }
}

variable "region" {
  description = "AWS region for the lab."
  type        = string
  default     = "ap-northeast-2"
}

variable "environment" {
  description = "Environment label, also used in IAM resource names."
  type        = string
  default     = "lab"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,15}$", var.environment))
    error_message = "Use 1–16 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "owner" {
  description = "Non-secret owner label used for resource tags."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "Provide a non-empty owner label."
  }
}

variable "configuration" {
  description = "FinOps topology. A is available in Phase 3."
  type        = string
  default     = "A"

  validation {
    condition     = var.configuration == "A"
    error_message = "Phase 3 supports only configuration A. B and C require Phase 7 design and approval."
  }
}

variable "ami_id" {
  description = "Optional region-specific AL2023 x86_64 AMI pin for repeatable experiments."
  type        = string
  default     = null

  validation {
    condition     = var.ami_id == null || can(regex("^ami-[0-9a-f]{17}$", var.ami_id))
    error_message = "Use a modern AWS AMI ID or null."
  }
}
