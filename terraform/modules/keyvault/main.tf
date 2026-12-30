# Vault names are globally unique, 3 to 24 characters, letters and numbers.
resource "azurerm_key_vault" "main" {
  name                = "kv${replace(var.namespace, "-", "")}${var.name_suffix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = var.tenant_id
  sku_name            = "standard"
  tags                = var.tags

  # Access is by role, not by per-vault access policies.
  rbac_authorization_enabled = true

  # Deleted vaults can be recovered for 7 days. Purge protection is off so the demo can
  # be destroyed and rebuilt with the same name.
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
}
