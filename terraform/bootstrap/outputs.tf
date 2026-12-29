output "resource_group_name" {
  value = azurerm_resource_group.state.name
}

output "storage_account_name" {
  value = azurerm_storage_account.state.name
}

output "container_name" {
  value = azurerm_storage_container.state.name
}

output "app_resource_group_name" {
  value = azurerm_resource_group.app.name
}

output "registry_name" {
  value = azurerm_container_registry.main.name
}

output "registry_login_server" {
  value = azurerm_container_registry.main.login_server
}

output "app_identity_name" {
  value = azurerm_user_assigned_identity.app.name
}

output "github_plan_client_id" {
  value = azurerm_user_assigned_identity.github_plan.client_id
}

output "github_deploy_client_id" {
  value = azurerm_user_assigned_identity.github_deploy.client_id
}

output "tenant_id" {
  value = data.azurerm_client_config.current.tenant_id
}
