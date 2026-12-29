# The bootstrap created this storage account, so it can only store its own state here
# after the first apply. Its state has its own file, separate from the app's.
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-rtc-tfstate"
    storage_account_name = "strtctfstate02cdc38a"
    container_name       = "tfstate"
    key                  = "bootstrap.tfstate"
    use_azuread_auth     = true
  }
}
