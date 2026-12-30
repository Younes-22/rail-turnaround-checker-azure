locals {
  namespace   = "${var.project}-${var.environment}"
  name_suffix = substr(replace(var.subscription_id, "-", ""), 0, 8)

  tags = {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }
}

# Created by the bootstrap, so the pipeline's roles can be limited to this group.
data "azurerm_resource_group" "main" {
  name = "rg-${local.namespace}"
}

module "network" {
  source = "./modules/network"

  namespace           = local.namespace
  resource_group_name = data.azurerm_resource_group.main.name
  location            = var.location
  tags                = local.tags
}

module "monitoring" {
  source = "./modules/monitoring"

  namespace           = local.namespace
  resource_group_name = data.azurerm_resource_group.main.name
  location            = var.location
  tags                = local.tags
}

# Created by the bootstrap. The registry name follows the same pattern as there.
data "azurerm_container_registry" "main" {
  name                = "acr${replace(local.namespace, "-", "")}${local.name_suffix}"
  resource_group_name = data.azurerm_resource_group.main.name
}

data "azurerm_user_assigned_identity" "app" {
  name                = "id-${local.namespace}"
  resource_group_name = data.azurerm_resource_group.main.name
}

data "azurerm_client_config" "current" {}

module "keyvault" {
  source = "./modules/keyvault"

  namespace           = local.namespace
  name_suffix         = local.name_suffix
  resource_group_name = data.azurerm_resource_group.main.name
  location            = var.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  tags                = local.tags
}

module "database" {
  source = "./modules/database"

  namespace           = local.namespace
  name_suffix         = local.name_suffix
  resource_group_name = data.azurerm_resource_group.main.name
  location            = var.location
  subnet_id           = module.network.db_subnet_id
  vnet_id             = module.network.vnet_id
  key_vault_id        = module.keyvault.id
  tags                = local.tags
}

module "container_app" {
  source = "./modules/container_app"

  namespace                   = local.namespace
  resource_group_name         = data.azurerm_resource_group.main.name
  location                    = var.location
  subnet_id                   = module.network.app_subnet_id
  log_analytics_workspace_id  = module.monitoring.workspace_id
  registry_login_server       = data.azurerm_container_registry.main.login_server
  identity_id                 = data.azurerm_user_assigned_identity.app.id
  image                       = "${data.azurerm_container_registry.main.login_server}/rtc:${var.image_tag}"
  database_host               = module.database.host
  database_name               = module.database.database_name
  database_user               = module.database.admin_login
  database_password_secret_id = module.database.password_secret_id
  alert_email                 = var.alert_email
  tags                        = local.tags
}
