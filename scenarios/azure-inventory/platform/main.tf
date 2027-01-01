# What one team shares with others. Its plan does not know who uses it.
# Everything here is free: nothing runs, and the services are empty.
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
  features {
    key_vault {
      # The identity of the lab cannot manage deleted vaults, which belong to the subscription.
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = false
    }
  }
  resource_provider_registrations = "none"
}

variable "suffix" {
  description = "Makes the names unique; only digits."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{6,14}$", var.suffix))
    error_message = "Use 6 to 14 digits."
  }
}

locals {
  tags = { purpose = "inventory-test" }
}

data "azurerm_client_config" "current" {}

data "azurerm_resource_group" "lab" {
  name = "rg-andesops-lab"
}

resource "azurerm_virtual_network" "app" {
  name                = "vnet-inventory-app"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  address_space       = ["10.40.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "app" {
  for_each             = { app = 1, data = 2 }
  name                 = "snet-${each.key}"
  resource_group_name  = data.azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.app.name
  address_prefixes     = ["10.40.${each.value}.0/24"]
}

resource "azurerm_storage_account" "logs" {
  name                            = "stinv${var.suffix}"
  location                        = data.azurerm_resource_group.lab.location
  resource_group_name             = data.azurerm_resource_group.lab.name
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  allow_nested_items_to_be_public = false
  tags                            = local.tags
}

resource "azurerm_key_vault" "secrets" {
  name                       = "kvinv${var.suffix}"
  location                   = data.azurerm_resource_group.lab.location
  resource_group_name        = data.azurerm_resource_group.lab.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  tags                       = local.tags
}

# Serverless charges only for requests and stored data, and here there are none.
resource "azurerm_cosmosdb_account" "orders" {
  name                = "cosmos-inv-${var.suffix}"
  location            = "centralus"
  resource_group_name = data.azurerm_resource_group.lab.name
  offer_type          = "Standard"
  tags                = local.tags

  capabilities {
    name = "EnableServerless"
  }
  consistency_policy {
    consistency_level = "Session"
  }
  geo_location {
    location          = "centralus"
    failover_priority = 0
  }
}

# F1 is the free size.
resource "azurerm_service_plan" "web" {
  name                = "plan-inventory"
  location            = "mexicocentral"
  resource_group_name = data.azurerm_resource_group.lab.name
  os_type             = "Linux"
  sku_name            = "F1"
  tags                = local.tags
}

resource "azurerm_shared_image_gallery" "images" {
  name                = "gal_inventory"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  tags                = local.tags
}
