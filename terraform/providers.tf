provider "azurerm" {
  features {}

  subscription_id = var.subscription_id

  # The service namespaces were registered once by hand. The pipeline's identities only have
  # rights on one resource group, so the provider must not try to register anything.
  resource_provider_registrations = "none"
}
