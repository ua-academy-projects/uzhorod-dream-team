locals {
  vms = merge(var.instances, var.bastion == null ? {} : { bastion = merge(var.bastion, { public_ip = true, data_disks = {}, groups = [] }) })
}

resource "azurerm_public_ip" "vm" {
  for_each            = { for key, vm in local.vms : key => vm if vm.public_ip }
  name                = "${each.value.name}-ip"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = each.value.zone == null ? null : [each.value.zone]
}

resource "azurerm_network_interface" "vm" {
  for_each            = local.vms
  name                = "${each.value.name}-nic"
  location            = var.location
  resource_group_name = var.resource_group_name
  ip_configuration {
    name                          = "primary"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = each.value.network_ip == null ? "Dynamic" : "Static"
    private_ip_address            = each.value.network_ip
    public_ip_address_id          = try(azurerm_public_ip.vm[each.key].id, null)
  }
}

resource "azurerm_network_interface_application_security_group_association" "vm" {
  for_each                      = local.vms
  network_interface_id          = azurerm_network_interface.vm[each.key].id
  application_security_group_id = var.application_security_group_ids[each.value.role]
}

resource "azurerm_linux_virtual_machine" "vm" {
  for_each              = local.vms
  name                  = each.value.name
  location              = var.location
  resource_group_name   = var.resource_group_name
  size                  = each.value.machine_type
  zone                  = each.value.zone
  admin_username        = var.admin_user
  network_interface_ids = [azurerm_network_interface.vm[each.key].id]
  # The bastion moves SSH to its own port before anyone can reach it.
  custom_data = each.key == "bastion" ? base64encode(templatefile("${path.module}/bastion.cloud-init.yaml", { ssh_port = var.bastion.ssh_port })) : null

  admin_ssh_key {
    username   = var.admin_user
    public_key = var.ssh_public_key
  }
  os_disk {
    caching              = "ReadWrite"
    storage_account_type = each.value.boot_disk.type
    disk_size_gb         = each.value.boot_disk.size_gb
  }
  source_image_reference {
    publisher = var.images[each.value.image].publisher
    offer     = var.images[each.value.image].offer
    sku       = var.images[each.value.image].sku
    version   = try(var.images[each.value.image].version, null) == null ? "latest" : var.images[each.value.image].version
  }
  # The VM's own identity: Key Vault and the registry grant it access (modules/access/azure).
  identity {
    type = "SystemAssigned"
  }
  lifecycle {
    ignore_changes = [source_image_reference, custom_data]
  }
}

resource "azurerm_managed_disk" "data" {
  for_each             = merge([for key, vm in local.vms : { for name, disk in vm.data_disks : "${key}/${name}" => merge(disk, { vm = key, name = "${vm.name}-${name}", zone = vm.zone }) }]...)
  name                 = each.value.name
  location             = var.location
  resource_group_name  = var.resource_group_name
  storage_account_type = each.value.type
  disk_size_gb         = each.value.size_gb
  create_option        = "Empty"
  zone                 = each.value.zone
}

resource "azurerm_virtual_machine_data_disk_attachment" "data" {
  for_each           = azurerm_managed_disk.data
  managed_disk_id    = each.value.id
  virtual_machine_id = azurerm_linux_virtual_machine.vm[split("/", each.key)[0]].id
  lun                = index(sort([for key in keys(azurerm_managed_disk.data) : key if split("/", key)[0] == split("/", each.key)[0]]), each.key)
  caching            = "ReadWrite"
}
