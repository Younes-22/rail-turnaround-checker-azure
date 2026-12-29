output "vnet_id" {
  description = "ID of the VNet."
  value       = azurerm_virtual_network.main.id
}

output "app_subnet_id" {
  description = "Subnet for the Container Apps environment."
  value       = azurerm_subnet.app.id
}

output "db_subnet_id" {
  description = "Subnet reserved for PostgreSQL."
  value       = azurerm_subnet.db.id
}
