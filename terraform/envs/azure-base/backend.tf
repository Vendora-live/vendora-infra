# Remote state lives in the storage account this stack creates. The account name
# comes from backend.hcl. First run: see first-run/backend_override.tf.example.
terraform {
  backend "azurerm" {
    resource_group_name = "rg-vendora-base"
    container_name      = "tfstate"
    key                 = "azure-base.tfstate"
    use_azuread_auth    = true
  }
}
