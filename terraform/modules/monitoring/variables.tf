variable "namespace" {
  description = "Prefix for resource names, for example rtc-prod."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group to create the workspace in."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "retention_days" {
  description = "How many days logs are kept. 30 is the minimum for this tier and is included in the price."
  type        = number
  default     = 30

  validation {
    condition     = var.retention_days >= 30 && var.retention_days <= 730
    error_message = "retention_days must be between 30 and 730."
  }
}

variable "daily_quota_gb" {
  description = "Most data the workspace takes in per day. Stops a noisy app from running up the bill."
  type        = number
  default     = 0.5

  validation {
    condition     = var.daily_quota_gb >= 0.023
    error_message = "daily_quota_gb must be at least 0.023."
  }
}

variable "tags" {
  description = "Tags to put on every resource."
  type        = map(string)
  default     = {}
}
