data "azurerm_key_vault_secret" "db_admin" {
  name         = "db-admin-password"
  key_vault_id = data.azurerm_key_vault.base.id
}

# The database vendora_db is created by the db-load job, so that vendora_admin
# owns it. A destroy deletes the data: staging is always reloaded from the dump.
resource "azurerm_postgresql_flexible_server" "main" {
  # Unique across Azure; the vault name already carries a random suffix.
  name                          = "psql-${var.key_vault_name}"
  resource_group_name           = azurerm_resource_group.main.name
  location                      = azurerm_resource_group.main.location
  version                       = "18"
  sku_name                      = "B_Standard_B1ms"
  storage_mb                    = 32768
  auto_grow_enabled             = false
  backup_retention_days         = 7
  geo_redundant_backup_enabled  = false
  public_network_access_enabled = false
  delegated_subnet_id           = azurerm_subnet.db.id
  private_dns_zone_id           = azurerm_private_dns_zone.db.id
  administrator_login           = "vendora_admin"
  administrator_password        = data.azurerm_key_vault_secret.db_admin.value
  tags                          = merge(local.tags, { Component = "database" })

  lifecycle {
    ignore_changes = [zone] # Azure picks one
  }

  depends_on = [
    azurerm_private_dns_zone_virtual_network_link.db,
    azurerm_subnet_network_security_group_association.db,
  ]
}
