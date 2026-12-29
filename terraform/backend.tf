# Remote state in the storage account created by bootstrap.
# Fill in the names from the bootstrap outputs, then run `terraform init`.

terraform {
  backend "azurerm" {
    resource_group_name  = "rg-rtc-tfstate"
    storage_account_name = "strtctfstate02cdc38a"
    container_name       = "tfstate"
    key                  = "prod.tfstate" # file name inside the container
    use_azuread_auth     = true           # reads/writes with my login instead of storage access key
  }
}
