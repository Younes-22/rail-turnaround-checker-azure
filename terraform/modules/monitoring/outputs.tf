output "workspace_id" {
  description = "ID of the Log Analytics workspace. The Container Apps environment sends its logs here."
  value       = azurerm_log_analytics_workspace.main.id
}
