# Things that must exist before the pipeline first runs: the app's resource group,
# the registry the first image is pushed to, and the identity the app runs as.

locals {
  namespace = "${var.project}-${var.environment}"

  tags = {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }
}

# Created here so the pipeline's roles can be limited to this one group.
resource "azurerm_resource_group" "app" {
  name     = "rg-${local.namespace}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_container_registry" "main" {
  name                = "acr${replace(local.namespace, "-", "")}${substr(replace(var.subscription_id, "-", ""), 0, 8)}"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  sku                 = "Basic"
  admin_enabled       = false # no shared password; access is through roles only
  tags                = local.tags
}

# The identity the running app uses. It has no password.
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-${local.namespace}"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  tags                = local.tags
}

resource "azurerm_role_assignment" "app_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
  principal_type       = "ServicePrincipal"
}

# Read secrets from any vault in the app resource group. The vault is created later by the
# root, so the role is given on the group.
resource "azurerm_role_assignment" "app_key_vault_secrets" {
  scope                = azurerm_resource_group.app.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
  principal_type       = "ServicePrincipal"
}
