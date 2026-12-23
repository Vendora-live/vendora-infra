resource "azurerm_container_app_environment" "main" {
  name                               = "cae-vendora-test"
  resource_group_name                = azurerm_resource_group.main.name
  location                           = var.apps_location
  infrastructure_subnet_id           = azurerm_subnet.apps.id
  infrastructure_resource_group_name = "rg-vendora-test-aca-infra"
  logs_destination                   = "log-analytics"
  log_analytics_workspace_id         = azurerm_log_analytics_workspace.main.id

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  tags = merge(local.tags, { Component = "network" })

  depends_on = [
    azurerm_virtual_network_peering.apps_to_db,
    azurerm_virtual_network_peering.db_to_apps,
    azurerm_private_dns_zone_virtual_network_link.apps,
  ]
}

resource "azurerm_container_app_environment_storage" "uploads" {
  name                         = "uploads"
  container_app_environment_id = azurerm_container_app_environment.main.id
  account_name                 = var.data_storage_account
  access_key                   = data.azurerm_storage_account.data.primary_access_key
  share_name                   = "uploads"
  access_mode                  = "ReadWrite"
}

resource "azurerm_container_app_environment_storage" "seed" {
  name                         = "seed"
  container_app_environment_id = azurerm_container_app_environment.main.id
  account_name                 = var.data_storage_account
  access_key                   = data.azurerm_storage_account.data.primary_access_key
  share_name                   = "seed"
  access_mode                  = "ReadOnly"
}
