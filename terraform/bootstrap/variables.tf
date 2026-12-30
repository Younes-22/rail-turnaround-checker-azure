variable "subscription_id" {
  description = "Azure subscription to create the state storage in."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "uksouth"
}

variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "rtc"
}

variable "environment" {
  description = "Environment name, used in resource names, tags and the GitHub environment."
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "github_owner" {
  description = "GitHub user or organisation that owns the repository."
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name that is allowed to sign in to Azure."
  type        = string
}

variable "github_owner_id" {
  description = "Numeric ID of the GitHub owner. GitHub puts it in the sign-in claim."
  type        = string
}

variable "github_repo_id" {
  description = "Numeric ID of the GitHub repository. GitHub puts it in the sign-in claim."
  type        = string
}
