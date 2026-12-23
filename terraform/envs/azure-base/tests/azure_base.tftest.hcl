# Run with no cloud credentials in the environment; every provider is mocked.
mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      object_id = "11111111-1111-1111-1111-111111111111"
      tenant_id = "22222222-2222-2222-2222-222222222222"
    }
  }
  mock_resource "azurerm_storage_account" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-base/providers/Microsoft.Storage/storageAccounts/stvendora"
    }
  }
  mock_resource "azurerm_key_vault" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-base/providers/Microsoft.KeyVault/vaults/kv-vendora"
    }
  }
}
mock_provider "random" {
  mock_resource "random_string" {
    defaults = { result = "abc123" }
  }
}
mock_provider "time" {}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
  alert_emails    = ["alerts@example.com"]
}

run "state_is_locked_down" {
  assert {
    condition     = azurerm_storage_account.state.shared_access_key_enabled == false
    error_message = "State must be readable with Entra ID only, never with an account key"
  }
  assert {
    condition     = azurerm_storage_account.state.min_tls_version == "TLS1_2" && azurerm_storage_account.state.allow_nested_items_to_be_public == false
    error_message = "State account: TLS 1.2 and no anonymous access"
  }
  assert {
    condition     = azurerm_storage_account.state.blob_properties[0].versioning_enabled && azurerm_storage_account.state.blob_properties[0].delete_retention_policy[0].days == 14
    error_message = "State blobs must be versioned with 14 days of soft delete"
  }
  assert {
    condition     = azurerm_storage_container.state.container_access_type == "private"
    error_message = "State container must be private"
  }
  assert {
    condition     = azurerm_role_assignment.state_writer.scope == azurerm_storage_account.state.id && azurerm_role_assignment.state_writer.role_definition_name == "Storage Blob Data Contributor"
    error_message = "The operator gets blob access on the state account only"
  }
}

run "vault_uses_rbac" {
  assert {
    condition     = azurerm_key_vault.main.rbac_authorization_enabled && azurerm_key_vault.main.soft_delete_retention_days == 7
    error_message = "Vault: RBAC, 7 days of soft delete"
  }
  assert {
    condition     = azurerm_key_vault.main.purge_protection_enabled == false
    error_message = "Purge protection would keep the vault alive after 7 January"
  }
}

run "generated_secret_names" {
  assert {
    condition = toset([for s in azurerm_key_vault_secret.generated : s.name]) == toset([
      "db-admin-password", "api-db-pass", "api-redis-password", "api-jwt-secret", "ai-db-password",
    ])
    error_message = "Terraform must manage exactly the five generated secrets; user-typed ones never enter state"
  }
}

run "shares_exist" {
  assert {
    condition     = { for k, s in azurerm_storage_share.data : k => s.quota } == { uploads = 5, seed = 1 }
    error_message = "Shares: uploads 5 GB, seed 1 GB"
  }
  assert {
    condition     = azurerm_storage_account.data.allow_nested_items_to_be_public == false
    error_message = "Data account: no anonymous access"
  }
}

run "budget_thresholds" {
  assert {
    condition     = azurerm_consumption_budget_subscription.main.amount == 150
    error_message = "Budget must be 150 USD"
  }
  assert {
    condition = toset([for n in azurerm_consumption_budget_subscription.main.notification : "${n.threshold_type}-${n.threshold}"]) == toset([
      "Actual-33", "Actual-67", "Actual-100", "Forecasted-100",
    ])
    error_message = "Alerts at about 50/100/150 USD actual and 150 USD forecasted"
  }
}

run "all_tagged" {
  assert {
    condition = alltrue([
      for t in [
        azurerm_resource_group.main.tags,
        azurerm_storage_account.state.tags,
        azurerm_storage_account.data.tags,
        azurerm_key_vault.main.tags,
        azurerm_key_vault_secret.generated["db-admin-password"].tags,
      ] : length(setsubtract(["Project", "Env", "Component", "ManagedBy", "Repo"], keys(t))) == 0
    ])
    error_message = "Every taggable resource carries the five project tags"
  }
}
