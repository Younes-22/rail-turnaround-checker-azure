variable "namespace" {
  description = "Prefix for resource names, for example rtc-prod."
  type        = string
}

variable "name_suffix" {
  description = "Short fixed string that makes the server name globally unique."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group to create the database in."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "subnet_id" {
  description = "Delegated subnet the server lives in. It has no public address."
  type        = string
}

variable "vnet_id" {
  description = "VNet that can resolve the server's private DNS name."
  type        = string
}

variable "key_vault_id" {
  description = "Vault the admin password is stored in."
  type        = string
}

variable "sku_name" {
  description = "Server size. B_Standard_B1ms is the cheapest."
  type        = string
  default     = "B_Standard_B1ms"
}

variable "storage_mb" {
  description = "Storage in MB. 32768 is the smallest."
  type        = number
  default     = 32768
}

variable "backup_retention_days" {
  description = "How many days of backups are kept, for restoring to a point in time."
  type        = number
  default     = 7

  validation {
    condition     = var.backup_retention_days >= 7 && var.backup_retention_days <= 35
    error_message = "backup_retention_days must be between 7 and 35."
  }
}

variable "tags" {
  description = "Tags to put on every resource."
  type        = map(string)
  default     = {}
}
