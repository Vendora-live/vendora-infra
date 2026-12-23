resource "azurerm_container_app_environment" "main" {
  name                               = "cae-vendora-test"
  resource_group_name                = azurerm_resource_group.main.name
  location                           = azurerm_resource_group.main.location
  infrastructure_subnet_id           = azurerm_subnet.apps.id
  infrastructure_resource_group_name = "rg-vendora-test-aca-infra"
  logs_destination                   = "log-analytics"
  log_analytics_workspace_id         = azurerm_log_analytics_workspace.main.id

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  tags = merge(local.tags, { Component = "network" })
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
