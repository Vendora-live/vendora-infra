# Staging on Azure. Everything here is charged by the hour and can be destroyed
# at any time; what must survive (secrets, dump, images) is in azure-base.

locals {
  tags = {
    Project   = "vendora"
    Env       = "test"
    ManagedBy = "terraform"
    Repo      = "vendora-infra"
  }

  web_host = "test.${var.domain}"
  # Below web_host on purpose: login cookies are shared through
  # COOKIE_DOMAIN=test.vendora.live and never reach production.
  api_host = "api.test.${var.domain}"
}

resource "azurerm_resource_group" "main" {
  name     = "rg-vendora-test"
  location = var.location
  tags     = merge(local.tags, { Component = "network" })
}

data "azurerm_key_vault" "base" {
  name                = var.key_vault_name
  resource_group_name = "rg-vendora-base"
}

data "azurerm_storage_account" "data" {
  name                = var.data_storage_account
  resource_group_name = "rg-vendora-base"
}

resource "azurerm_log_analytics_workspace" "main" {
  name                = "log-vendora-staging"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.5 # cost ceiling
  tags                = merge(local.tags, { Component = "monitoring" })
}
