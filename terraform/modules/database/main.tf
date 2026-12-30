resource "random_password" "admin" {
  length  = 32
  special = false # letters and numbers only, so it never needs escaping in a connection string
}

# The password lives in the vault. The app reads it from there.
resource "azurerm_key_vault_secret" "admin_password" {
  name         = "database-password"
  value        = random_password.admin.result
  key_vault_id = var.key_vault_id
  tags         = var.tags
}

# The server has no public address. It is reached by name, through this private DNS zone.
resource "azurerm_private_dns_zone" "main" {
  name                = "${var.namespace}.private.postgres.database.azure.com"
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "main" {
  name                = "link-${var.namespace}"
  private_dns_zone_id = azurerm_private_dns_zone.main.id
  virtual_network_id  = var.vnet_id
  tags                = var.tags
}

resource "azurerm_postgresql_flexible_server" "main" {
  name                = "psql-${var.namespace}-${var.name_suffix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  version             = "16"
  zone                = "1"
  tags                = var.tags

  sku_name   = var.sku_name
  storage_mb = var.storage_mb

  delegated_subnet_id           = var.subnet_id
  private_dns_zone_id           = azurerm_private_dns_zone.main.id
  public_network_access_enabled = false

  administrator_login    = "rtcadmin"
  administrator_password = random_password.admin.result

  backup_retention_days        = var.backup_retention_days
  geo_redundant_backup_enabled = false

  depends_on = [azurerm_private_dns_zone_virtual_network_link.main]
}

resource "azurerm_postgresql_flexible_server_database" "main" {
  name      = "rtc"
  server_id = azurerm_postgresql_flexible_server.main.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}
