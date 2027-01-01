# Another team uses what the first one shares, from its own Terraform project.
# Everything here is free: the group of machines has 0 instances.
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

variable "suffix" {
  description = "The same value as in the platform project."
  type        = string
}

variable "public_key" {
  description = "An SSH public key. Nobody can use it, because no machine starts."
  type        = string
}

locals {
  tags = { purpose = "inventory-test" }
}

data "azurerm_resource_group" "lab" {
  name = "rg-andesops-lab"
}

data "azurerm_virtual_network" "app" {
  name                = "vnet-inventory-app"
  resource_group_name = data.azurerm_resource_group.lab.name
}

data "azurerm_subnet" "shared" {
  for_each             = toset(["app", "data"])
  name                 = "snet-${each.key}"
  virtual_network_name = data.azurerm_virtual_network.app.name
  resource_group_name  = data.azurerm_resource_group.lab.name
}

data "azurerm_storage_account" "logs" {
  name                = "stinv${var.suffix}"
  resource_group_name = data.azurerm_resource_group.lab.name
}

data "azurerm_key_vault" "secrets" {
  name                = "kvinv${var.suffix}"
  resource_group_name = data.azurerm_resource_group.lab.name
}

data "azurerm_cosmosdb_account" "orders" {
  name                = "cosmos-inv-${var.suffix}"
  resource_group_name = data.azurerm_resource_group.lab.name
}

data "azurerm_shared_image_gallery" "images" {
  name                = "gal_inventory"
  resource_group_name = data.azurerm_resource_group.lab.name
}

resource "azurerm_virtual_network" "hub" {
  name                = "vnet-inventory-hub"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  address_space       = ["10.41.0.0/16"]
  tags                = local.tags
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
  tags                = local.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = data.azurerm_subnet.shared["data"].id
    private_ip_address_allocation = "Dynamic"
  }
}

# The machines read the database with this identity.
resource "azurerm_user_assigned_identity" "machines" {
  name                = "id-inventory-machines"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  tags                = local.tags
}

resource "azurerm_role_assignment" "machines_read_orders" {
  scope                = data.azurerm_cosmosdb_account.orders.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.machines.principal_id
  principal_type       = "ServicePrincipal"
}

# They keep their diagnostics in the shared storage account.
resource "azurerm_linux_virtual_machine_scale_set" "machines" {
  name                = "vmss-inventory"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  sku                 = "Standard_B2ts_v2"
  instances           = 0
  admin_username      = "andesops"
  tags                = local.tags

  admin_ssh_key {
    username   = "andesops"
    public_key = var.public_key
  }
  boot_diagnostics {
    storage_account_uri = data.azurerm_storage_account.logs.primary_blob_endpoint
  }
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.machines.id]
  }
  network_interface {
    name    = "main"
    primary = true
    ip_configuration {
      name      = "internal"
      primary   = true
      subnet_id = data.azurerm_subnet.shared["app"].id
    }
  }
  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }
  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

# Inside the gallery of the first team, which does not know it.
resource "azurerm_shared_image" "base" {
  name                = "base"
  gallery_name        = data.azurerm_shared_image_gallery.images.name
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  os_type             = "Linux"
  tags                = local.tags

  identifier {
    publisher = "AndesOps"
    offer     = "inventory-test"
    sku       = "base"
  }
}
