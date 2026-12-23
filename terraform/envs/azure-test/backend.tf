terraform {
  backend "azurerm" {
    resource_group_name = "rg-vendora-base"
    container_name      = "tfstate"
    key                 = "azure-test.tfstate"
    use_azuread_auth    = true
  }
}
