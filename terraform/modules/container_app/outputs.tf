output "app_url" {
  description = "Public address of the app."
  value       = "https://${azurerm_container_app.main.ingress[0].fqdn}"
}

output "app_id" {
  description = "Resource ID of the container app."
  value       = azurerm_container_app.main.id
}
