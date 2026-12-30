output "host" {
  description = "Private address of the server."
  value       = azurerm_postgresql_flexible_server.main.fqdn
}

output "database_name" {
  description = "Name of the database."
  value       = azurerm_postgresql_flexible_server_database.main.name
}

output "admin_login" {
  description = "Admin user name. The password is in the vault."
  value       = azurerm_postgresql_flexible_server.main.administrator_login
}

output "password_secret_id" {
  description = "ID of the vault secret holding the admin password, without a version so it follows rotation."
  value       = azurerm_key_vault_secret.admin_password.versionless_id
}
