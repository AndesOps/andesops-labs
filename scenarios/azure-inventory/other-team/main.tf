# Another team connects to that network from its own Terraform project.
terraform {
  required_version = ">= 1.10.0, < 2.0.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "5.16.0"
    }
  }
}

provider "azurerm" {
  features {}
  resource_provider_registrations = "none"
}

data "azurerm_resource_group" "lab" {
  name = "rg-andesops-lab"
}

data "azurerm_virtual_network" "app" {
  name                = "vnet-inventory-app"
  resource_group_name = data.azurerm_resource_group.lab.name
}

data "azurerm_subnet" "data" {
  name                 = "snet-data"
  virtual_network_name = data.azurerm_virtual_network.app.name
  resource_group_name  = data.azurerm_resource_group.lab.name
}

resource "azurerm_virtual_network" "hub" {
  name                = "vnet-inventory-hub"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  address_space       = ["10.41.0.0/16"]
  tags                = { purpose = "inventory-test" }
}

resource "azurerm_virtual_network_peering" "hub_to_app" {
  name                      = "hub-to-app"
  resource_group_name       = data.azurerm_resource_group.lab.name
  virtual_network_name      = azurerm_virtual_network.hub.name
  remote_virtual_network_id = data.azurerm_virtual_network.app.id
}

resource "azurerm_virtual_network_peering" "app_to_hub" {
  name                      = "app-to-hub"
  resource_group_name       = data.azurerm_resource_group.lab.name
  virtual_network_name      = data.azurerm_virtual_network.app.name
  remote_virtual_network_id = azurerm_virtual_network.hub.id
  depends_on                = [azurerm_virtual_network_peering.hub_to_app]
}

resource "azurerm_network_interface" "worker" {
  name                = "nic-inventory-worker"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  tags                = { purpose = "inventory-test" }

  ip_configuration {
    name                          = "internal"
    subnet_id                     = data.azurerm_subnet.data.id
    private_ip_address_allocation = "Dynamic"
  }
}
