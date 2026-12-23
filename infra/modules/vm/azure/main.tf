locals {
  name  = "${var.name_prefix}-${var.key}"
  image = split(":", var.spec.image)
  nvme  = can(regex("_v[6-9]$", var.spec.machine_type))
}

resource "azurerm_network_interface" "vm" {
  name                           = local.name
  resource_group_name            = var.resource_group_name
  location                       = var.location
  accelerated_networking_enabled = local.nvme

  ip_configuration {
    name                          = "primary"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.spec.ip
  }
}

resource "azurerm_linux_virtual_machine" "vm" {
  name                            = local.name
  computer_name                   = local.name
  resource_group_name             = var.resource_group_name
  location                        = var.location
  zone                            = var.zone
  size                            = var.spec.machine_type
  admin_username                  = var.admin_user
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.vm.id]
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
    iss-key    = var.key
    iss-role   = var.spec.role == "server" ? "k3s" : "k3s-agent"
  }

  lifecycle {
    ignore_changes = [custom_data, source_image_reference]
  }
}

