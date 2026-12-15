# Linux VMs. The network tags of a VM become the application security groups of its NIC (firewall module),
# the image is "<publisher>:<offer>:<sku>".

locals {
  instances = { for name, vm in var.instances : name => vm if vm.cloud == "azure" }

  # "<vm>/<tag>" => { vm, tag }
  tag_bindings = {
    for b in flatten([
      for name, vm in local.instances : [for tag in vm.tags : { key = "${name}/${tag}", vm = name, tag = tag }]
    ]) : b.key => b
  }
}

# an external IP only for VMs in the public subnet
resource "azurerm_public_ip" "vm" {
  for_each = { for name, vm in local.instances : name => vm if vm.public_ip }

  name                = "${each.key}-ip"
  location            = var.region
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = [each.value.zone]
}

resource "azurerm_network_interface" "vm" {
  for_each = local.instances

  name                = "${each.key}-nic"
  location            = var.region
  resource_group_name = var.resource_group_name
  # the bastion is a Tailscale subnet router: it forwards packets that are not its own
  ip_forwarding_enabled = each.value.role == "bastion"

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.subnet_ids[each.value.subnet]
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = try(azurerm_public_ip.vm[each.key].id, null)
  }
}

resource "azurerm_network_interface_application_security_group_association" "vm" {
  for_each = local.tag_bindings

  network_interface_id          = azurerm_network_interface.vm[each.value.vm].id
  application_security_group_id = var.application_security_groups[each.value.tag]
}

resource "azurerm_linux_virtual_machine" "vm" {
  for_each = local.instances

  name                  = each.key
  location              = var.region
  resource_group_name   = var.resource_group_name
  size                  = each.value.machine_type
  zone                  = each.value.zone
  network_interface_ids = [azurerm_network_interface.vm[each.key].id]

  admin_username                  = var.access["azure"].user
  disable_password_authentication = true

  admin_ssh_key {
    username   = var.access["azure"].user
    public_key = var.access["azure"].public_key
  }

  os_disk {
    caching              = "ReadWrite"
    disk_size_gb         = each.value.disk_size_gb
    storage_account_type = each.value.disk_type
  }

  source_image_reference {
    publisher = split(":", each.value.image)[0]
    offer     = split(":", each.value.image)[1]
    sku       = split(":", each.value.image)[2]
    version   = "latest"
  }

  secure_boot_enabled = each.value.secure_boot
  vtpm_enabled        = true

  tags = {
    project = var.name
    role    = each.value.role
  }

  # the NSG denies everything that is not allowed by tag: a VM must not boot before its NIC is in its groups
  depends_on = [azurerm_network_interface_application_security_group_association.vm]
}
