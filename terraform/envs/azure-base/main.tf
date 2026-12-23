# What must survive a destroy of azure-test: Terraform state, secrets, the seed
# dump, product images and the budget alarm. Costs a few cents a month.
# Everything is removed for good on 2027-01-07 (see vendora-infra/CLAUDE.md).

locals {
  tags = {
    Project   = "vendora"
    Env       = "test"
    ManagedBy = "terraform"
    Repo      = "vendora-infra"
  }
}

data "azurerm_client_config" "current" {}

# Storage account and vault names are unique across all of Azure.
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

resource "azurerm_resource_group" "main" {
  name     = "rg-vendora-base"
  location = var.location
  tags     = merge(local.tags, { Component = "state" })
}

# No IP rule: the operator's home address changes. Entra ID sign-in is the only way in.
#trivy:ignore:AVD-AZU-0012
resource "azurerm_storage_account" "state" {
  name                            = "stvendoratf${random_string.suffix.result}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  # State holds secrets: Entra ID sign-in only, no account key that could leak.
  shared_access_key_enabled = false

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 14
    }
  }

  tags = merge(local.tags, { Component = "state" })

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_container" "state" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

# Subscription Owner does not include reading blobs.
resource "azurerm_role_assignment" "state_writer" {
  scope                = azurerm_storage_account.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}
