locals {
  name  = "${var.name_prefix}-azure-jump"
  image = split(":", var.spec.image)
  nvme  = can(regex("_v[6-9]$", var.spec.machine_type))
}

resource "azurerm_public_ip" "bastion" {
  name                = "${local.name}-external"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = [var.zone]
}

resource "azurerm_network_interface" "bastion" {
  name                           = local.name
  resource_group_name            = var.resource_group_name
  location                       = var.location
  ip_forwarding_enabled          = true
  accelerated_networking_enabled = local.nvme

  ip_configuration {
    name                          = "primary"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.spec.ip
    public_ip_address_id          = azurerm_public_ip.bastion.id
  }
}

resource "azurerm_linux_virtual_machine" "bastion" {
  name                            = local.name
  computer_name                   = local.name
  resource_group_name             = var.resource_group_name
  location                        = var.location
  zone                            = var.zone
  size                            = var.spec.machine_type
  admin_username                  = var.admin_user
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.bastion.id]
  custom_data                     = base64encode(var.user_data)
  disk_controller_type            = local.nvme ? "NVMe" : null

  admin_ssh_key {
    username   = var.admin_user
    public_key = var.ssh_public_key
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [var.identity.id]
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = var.spec.disk_type
    disk_size_gb         = max(var.spec.disk_gb, 30)
  }

  source_image_reference {
    publisher = local.image[0]
    offer     = local.image[1]
    sku       = local.image[2]
    version   = local.image[3]
  }

  tags = {
    iss-prefix = var.name_prefix
    iss-key    = "jump"
    iss-role   = "bastion"
  }

  lifecycle {
    ignore_changes = [custom_data, source_image_reference]
  }
}

resource "azurerm_route" "to_peer" {
  for_each = toset(var.routed_cidrs)

  name                   = "to-${replace(replace(each.value, ".", "-"), "/", "-")}"
  resource_group_name    = var.resource_group_name
  route_table_name       = var.route_table_name
  address_prefix         = each.value
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = var.spec.ip
}

