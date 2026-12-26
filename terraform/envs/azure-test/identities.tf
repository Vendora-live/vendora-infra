# One identity per app; each may read its own secrets and nothing else.
locals {
  identity_secrets = {
    api = [
      "api-db-pass", "api-redis-password", "api-jwt-secret", "api-mail-api-key",
      "api-stripe-secret-key", "api-stripe-webhook-secret-key",
      "api-google-client-id", "api-google-client-secret",
      "api-iyzico-api-key", "api-iyzico-secret-key",
      "api-firebase-credentials",
    ]
    ai        = ["ai-db-password", "ai-openai-api-key"]
    redis     = ["api-redis-password"]
    "db-load" = ["db-admin-password", "api-db-pass", "ai-db-password"]
  }

  secret_readers = merge([
    for app, secrets in local.identity_secrets : {
      for s in secrets : "${app}/${s}" => { app = app, secret = s }
    }
  ]...)

  secret_uri = {
    for s in distinct(flatten(values(local.identity_secrets))) :
    s => "${data.azurerm_key_vault.base.vault_uri}secrets/${s}"
  }
}

resource "azurerm_user_assigned_identity" "app" {
  for_each = local.identity_secrets

  name                = "id-vendora-test-${each.key}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tags                = merge(local.tags, { Component = each.key })
}

resource "azurerm_role_assignment" "secret_reader" {
  for_each = local.secret_readers

  scope                = "${data.azurerm_key_vault.base.id}/secrets/${each.value.secret}"
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app[each.value.app].principal_id
  principal_type       = "ServicePrincipal"
}

# New roles take a moment to work; an app created earlier fails to read its secrets.
resource "time_sleep" "secret_roles" {
  create_duration = "90s"
  triggers = {
    readers = join(",", sort(keys(local.secret_readers)))
  }
  depends_on = [azurerm_role_assignment.secret_reader]
}
