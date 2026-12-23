# Two networks, because no single region offers both parts to the Free Trial:
# "main" holds the database (Sweden), "apps" holds Container Apps (Frankfurt).
resource "azurerm_virtual_network" "main" {
  name                = "vnet-vendora-test"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  address_space       = ["10.20.0.0/16"]
  tags                = merge(local.tags, { Component = "network" })
}

resource "azurerm_virtual_network" "apps" {
  name                = "vnet-vendora-test-apps"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.apps_location
  address_space       = ["10.21.0.0/16"]
  tags                = merge(local.tags, { Component = "network" })
}

resource "azurerm_virtual_network_peering" "apps_to_db" {
  name                      = "apps-to-db"
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.apps.name
  remote_virtual_network_id = azurerm_virtual_network.main.id
}

resource "azurerm_virtual_network_peering" "db_to_apps" {
  name                      = "db-to-apps"
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.main.name
  remote_virtual_network_id = azurerm_virtual_network.apps.id
}

resource "azurerm_subnet" "apps" {
  name                 = "snet-apps"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.apps.name
  address_prefixes     = ["10.21.0.0/26"]

  delegation {
    name = "container-apps"

    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_subnet" "db" {
  name                 = "snet-db"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.20.1.0/28"]

  delegation {
    name = "postgresql"

    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_network_security_group" "db" {
  name                = "nsg-vendora-test-db"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  security_rule {
    name                       = "postgres-from-apps"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = one(azurerm_subnet.apps.address_prefixes)
    source_port_range          = "*"
    destination_address_prefix = one(azurerm_subnet.db.address_prefixes)
    destination_port_range     = "5432"
  }

  # Azure's built-in rule 65000 lets the whole VNet and its peers in.
  security_rule {
    name                       = "deny-rest-of-vnet"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_address_prefix      = "VirtualNetwork"
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "*"
  }

  tags = merge(local.tags, { Component = "network" })
}

resource "azurerm_subnet_network_security_group_association" "db" {
  subnet_id                 = azurerm_subnet.db.id
  network_security_group_id = azurerm_network_security_group.db.id
}

resource "azurerm_private_dns_zone" "db" {
  name                = "vendora-test.private.postgres.database.azure.com"
  resource_group_name = azurerm_resource_group.main.name
  tags                = merge(local.tags, { Component = "network" })
}

resource "azurerm_private_dns_zone_virtual_network_link" "db" {
  name                = "vnet-vendora-test"
  private_dns_zone_id = azurerm_private_dns_zone.db.id
  virtual_network_id  = azurerm_virtual_network.main.id
  tags                = merge(local.tags, { Component = "network" })
}

resource "azurerm_private_dns_zone_virtual_network_link" "apps" {
  name                = "vnet-vendora-test-apps"
  private_dns_zone_id = azurerm_private_dns_zone.db.id
  virtual_network_id  = azurerm_virtual_network.apps.id
  tags                = merge(local.tags, { Component = "network" })
}
