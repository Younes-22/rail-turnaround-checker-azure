variable "namespace" {
  description = "Prefix for resource names, for example rtc-prod."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group to create the app in."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "subnet_id" {
  description = "Subnet for the Container Apps environment."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace the environment sends its logs to."
  type        = string
}

variable "registry_login_server" {
  description = "Registry address the app pulls its image from."
  type        = string
}

variable "identity_id" {
  description = "Resource ID of the identity the app runs as. It must be allowed to pull from the registry."
  type        = string
}

variable "image" {
  description = "Full image name with tag, for example myregistry.azurecr.io/rtc:abc123."
  type        = string

  validation {
    condition     = !endswith(var.image, ":latest") && can(regex(":[^/]+$", var.image))
    error_message = "image must include a tag, and it must not be latest."
  }
}

variable "target_port" {
  description = "Port the container listens on."
  type        = number
  default     = 8000

  validation {
    condition     = var.target_port > 0 && var.target_port < 65536
    error_message = "target_port must be a valid port number."
  }
}

variable "cpu" {
  description = "CPU cores for the container."
  type        = number
  default     = 0.25
}

variable "memory" {
  description = "Memory for the container. Must match the CPU, for example 0.25 CPU with 0.5Gi."
  type        = string
  default     = "0.5Gi"
}

variable "min_replicas" {
  description = "Fewest copies running. 0 costs nothing when idle, but the first request after a quiet spell is slow."
  type        = number
  default     = 0

  validation {
    condition     = var.min_replicas >= 0
    error_message = "min_replicas cannot be negative."
  }
}

variable "max_replicas" {
  description = "Most copies running."
  type        = number
  default     = 1

  validation {
    condition     = var.max_replicas >= 1
    error_message = "max_replicas must be at least 1."
  }
}

variable "database_host" {
  description = "Private address of the database server."
  type        = string
}

variable "database_name" {
  description = "Name of the database."
  type        = string
}

variable "database_user" {
  description = "Database user name."
  type        = string
}

variable "database_password_secret_id" {
  description = "Vault secret holding the database password."
  type        = string
}

variable "alert_email" {
  description = "Address the restart alert emails."
  type        = string
}

variable "tags" {
  description = "Tags to put on every resource."
  type        = map(string)
  default     = {}
}
