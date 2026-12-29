variable "namespace" {
  description = "Prefix for resource names, for example rtc-prod."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group to create the network in."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "vnet_cidr" {
  description = "Address range of the VNet."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.vnet_cidr, 0))
    error_message = "vnet_cidr must be a valid CIDR range."
  }
}

variable "app_subnet_cidr" {
  description = "Subnet for the Container Apps environment. Cannot be resized later, and must be at least a /27."
  type        = string
  default     = "10.0.0.0/26"

  validation {
    condition     = can(cidrhost(var.app_subnet_cidr, 0)) && tonumber(split("/", var.app_subnet_cidr)[1]) <= 27
    error_message = "app_subnet_cidr must be a valid CIDR range of /27 or larger."
  }
}

variable "db_subnet_cidr" {
  description = "Subnet reserved for PostgreSQL."
  type        = string
  default     = "10.0.1.0/24"

  validation {
    condition     = can(cidrhost(var.db_subnet_cidr, 0))
    error_message = "db_subnet_cidr must be a valid CIDR range."
  }
}

variable "tags" {
  description = "Tags to put on every resource."
  type        = map(string)
  default     = {}
}
