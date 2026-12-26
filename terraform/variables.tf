variable "subscription_id" {
  description = "Azure subscription to deploy into."
  type        = string
}

variable "location" {
  description = "Azure region for everything."
  type        = string
  default     = "uksouth"
}

variable "project" {
  description = "Short name used in resource names."
  type        = string
  default     = "rtc"
}
