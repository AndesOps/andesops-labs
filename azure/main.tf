# Small network without hourly cost, used to review and apply real Azure changes.
terraform {
  # The storage account name comes from the pipeline.
  backend "azurerm" {
    container_name = "tfstate"
    key            = "azure-lab.tfstate"
  }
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

variable "resource_group_name" {
  type    = string
  default = "rg-andesops-lab"
}

# Read from Azure during the plan, which proves that the connection works.
data "azurerm_resource_group" "lab" {
  name = var.resource_group_name
}

resource "azurerm_virtual_network" "lab" {
  name                = "vnet-andesops-lab-v2"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  address_space       = ["10.20.0.0/16"]
}

resource "azurerm_subnet" "lab" {
  for_each             = { app = 1, data = 2 }
  name                 = "snet-${each.key}"
  resource_group_name  = data.azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.20.${each.value}.0/24"]
}

resource "azurerm_network_security_group" "app" {
  name                = "nsg-app"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.lab["app"].id
  network_security_group_id = azurerm_network_security_group.app.id
}

# Only HTTPS from inside the network.
resource "azurerm_network_security_rule" "https" {
  name                        = "AllowHttpsFromNetwork"
  resource_group_name         = data.azurerm_resource_group.lab.name
  network_security_group_name = azurerm_network_security_group.app.name
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_address_prefix       = "10.20.0.0/16"
  source_port_range           = "*"
  destination_address_prefix  = "*"
  destination_port_range      = "443"
}

resource "azurerm_route_table" "app" {
  name                = "rt-app"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
}

# Drops traffic to a range that the lab does not use.
resource "azurerm_route" "unused" {
  name                = "drop-unused-range"
  resource_group_name = data.azurerm_resource_group.lab.name
  route_table_name    = azurerm_route_table.app.name
  address_prefix      = "10.99.0.0/16"
  next_hop_type       = "None"
}

resource "azurerm_subnet_route_table_association" "app" {
  subnet_id      = azurerm_subnet.lab["app"].id
  route_table_id = azurerm_route_table.app.id
}
