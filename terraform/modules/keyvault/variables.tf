variable "namespace" {
  description = "Prefix for resource names, for example rtc-prod."
  type        = string
}

variable "name_suffix" {
  description = "Short fixed string that makes the vault name globally unique."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{4,12}$", var.name_suffix))
    error_message = "name_suffix must be 4 to 12 lowercase letters or numbers."
  }
}

variable "resource_group_name" {
  description = "Resource group to create the vault in."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "tenant_id" {
  description = "Azure AD tenant the vault belongs to."
  type        = string
}

variable "tags" {
  description = "Tags to put on every resource."
  type        = map(string)
  default     = {}
}
