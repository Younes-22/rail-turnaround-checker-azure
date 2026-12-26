# Remote state in the storage account created by bootstrap.
# Fill in the names from the bootstrap outputs, then run `terraform init`.
#
# terraform {
#   backend "azurerm" {
#     resource_group_name  = "<from bootstrap output>"
#     storage_account_name = "<from bootstrap output>"
#     container_name       = "tfstate"
#     key                  = "prod.tfstate"
#     use_azuread_auth     = true
#   }
# }
