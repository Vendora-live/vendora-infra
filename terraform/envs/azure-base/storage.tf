# Azure Files for the containers: product images and the (anonymised) seed dump.
# Container Apps can mount a share only with the account key, so the key stays on.
# No IP rule: uploads come from a changing home address. Holds only product
# images and the dump without personal data.
#trivy:ignore:AVD-AZU-0012
resource "azurerm_storage_account" "data" {
  name                            = "stvendoradata${random_string.suffix.result}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false

  tags = merge(local.tags, { Component = "storage" })
}

resource "azurerm_storage_share" "data" {
  for_each = {
    uploads = 5
    seed    = 1
  }

  name               = each.key
  storage_account_id = azurerm_storage_account.data.id
  quota              = each.value
}
