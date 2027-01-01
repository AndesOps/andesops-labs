# The network of one team. Its plan does not know who else uses it.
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

resource "azurerm_virtual_network" "app" {
  name                = "vnet-inventory-app"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  address_space       = ["10.40.0.0/16"]
  tags                = { purpose = "inventory-test" }
}

resource "azurerm_subnet" "app" {
  for_each             = { app = 1, data = 2 }
  name                 = "snet-${each.key}"
  resource_group_name  = data.azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.app.name
  address_prefixes     = ["10.40.${each.value}.0/24"]
}
