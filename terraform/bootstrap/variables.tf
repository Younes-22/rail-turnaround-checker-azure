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
