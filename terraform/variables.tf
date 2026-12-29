variable "subscription_id" {
  description = "Azure subscription to deploy into."
  type        = string
}

variable "location" {
  description = "Azure region for everything."
  type        = string
  default     = "uksouth"

  validation {
    condition     = contains(["uksouth", "ukwest"], var.location)
    error_message = "location must be uksouth or ukwest."
  }
}

variable "project" {
  description = "Short name used in resource names."
  type        = string
  default     = "rtc"
}

variable "environment" {
  description = "Environment name, used in resource names and tags."
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "image_tag" {
  description = "Tag of the app image to run, set by the pipeline to the commit SHA. Never latest."
  type        = string

  validation {
    condition     = var.image_tag != "latest"
    error_message = "image_tag must not be latest."
  }
}

variable "alert_email" {
  description = "Address the restart alert emails."
  type        = string
}
