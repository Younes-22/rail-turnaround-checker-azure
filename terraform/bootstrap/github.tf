# Two identities for GitHub Actions to sign in with (OIDC, so no stored secrets).
# Each is tied to the repo and to what the workflow is doing.

locals {
  github_issuer   = "https://token.actions.githubusercontent.com"
  github_audience = ["api://AzureADTokenExchange"]
  github_repo     = "${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}"
}

# Used on pull requests to run `terraform plan`. Read-only.
resource "azurerm_user_assigned_identity" "github_plan" {
  name                = "id-${local.namespace}-github-plan"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "github_plan" {
  name                      = "pull-requests"
  user_assigned_identity_id = azurerm_user_assigned_identity.github_plan.id
  issuer                    = local.github_issuer
  audience                  = local.github_audience
  subject                   = "repo:${local.github_repo}:pull_request"
}

# Used after a merge to push the image and run `terraform apply`.
resource "azurerm_user_assigned_identity" "github_deploy" {
  name                = "id-${local.namespace}-github-deploy"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  tags                = local.tags
}

# The build job runs on main.
resource "azurerm_federated_identity_credential" "github_deploy_main" {
  name                      = "main-branch"
  user_assigned_identity_id = azurerm_user_assigned_identity.github_deploy.id
  issuer                    = local.github_issuer
  audience                  = local.github_audience
  subject                   = "repo:${local.github_repo}:ref:refs/heads/main"
}

# The apply job waits for approval in the GitHub environment, which changes the subject.
resource "azurerm_federated_identity_credential" "github_deploy_environment" {
  name                      = "environment-${var.environment}"
  user_assigned_identity_id = azurerm_user_assigned_identity.github_deploy.id
  issuer                    = local.github_issuer
  audience                  = local.github_audience
  subject                   = "repo:${local.github_repo}:environment:${var.environment}"
}

# Plan: look at the app resource group, and read state.
resource "azurerm_role_assignment" "plan_reader" {
  scope                = azurerm_resource_group.app.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.github_plan.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "plan_state" {
  scope                = azurerm_storage_account.state.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.github_plan.principal_id
  principal_type       = "ServicePrincipal"
}

# Deploy: change things in the app resource group only, push images, and write state.
resource "azurerm_role_assignment" "deploy_contributor" {
  scope                = azurerm_resource_group.app.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.github_deploy.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "deploy_acr_push" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.github_deploy.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "deploy_state" {
  scope                = azurerm_storage_account.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.github_deploy.principal_id
  principal_type       = "ServicePrincipal"
}

# Terraform writes the database password into the vault. Contributor does not cover secrets.
resource "azurerm_role_assignment" "deploy_key_vault_secrets" {
  scope                = azurerm_resource_group.app.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = azurerm_user_assigned_identity.github_deploy.principal_id
  principal_type       = "ServicePrincipal"
}
