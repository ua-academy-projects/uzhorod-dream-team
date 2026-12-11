locals {
  name = "${var.config.prefix}-${var.name}"
  tags = { app = var.config.prefix, vm = var.name, managed-by = "terraform" }

  subnet_cidr = var.vm.bastion ? var.network.public_subnet : var.network.subnet_cidr
  internal_ip = cidrhost(local.subnet_cidr, var.vm.ip_index)

  bastion_user_data = templatefile("${path.module}/bastion.cloud-init.yaml.tftpl", {
    prefix           = var.config.prefix
    ssh_port         = var.config.ssh.bastion_port
    vault            = "${var.config.prefix}-kv"
    host_key_secret  = "${var.config.prefix}-ssh-host-key"
    tailscale_secret = "${var.config.prefix}-tailscale-auth-key"
    private_subnet   = var.network.subnet_cidr
    hostname         = "${var.config.prefix}-bastion-azure"
  })
}

data "azurerm_subscription" "current" {}

resource "azurerm_user_assigned_identity" "vm" {
  name                = local.name
  resource_group_name = var.resource_group
  location            = var.location
  tags                = local.tags
}

resource "azurerm_role_assignment" "role" {
  for_each             = toset(var.vm.roles)
  scope                = data.azurerm_subscription.current.id
  role_definition_name = each.key
  principal_id         = azurerm_user_assigned_identity.vm.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "secret" {
  for_each             = var.secret_ids
  scope                = each.value
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.vm.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_public_ip" "bastion" {
  count               = var.vm.bastion ? 1 : 0
  name                = local.name
  resource_group_name = var.resource_group
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = [var.zone]
  tags                = local.tags
}

resource "azurerm_network_interface" "vm" {
  name                  = local.name
  resource_group_name   = var.resource_group
  location              = var.location
  ip_forwarding_enabled = var.vm.bastion
  tags                  = local.tags

  ip_configuration {
    name                          = "primary"
    subnet_id                     = var.vm.bastion ? var.subnets.public : var.subnets.private
    private_ip_address_allocation = "Static"
    private_ip_address            = local.internal_ip
    public_ip_address_id          = var.vm.bastion ? azurerm_public_ip.bastion[0].id : null
  }
}

resource "azurerm_linux_virtual_machine" "vm" {
  name                  = local.name
  resource_group_name   = var.resource_group
  location              = var.location
  zone                  = var.zone
  size                  = var.vm.size
  network_interface_ids = [azurerm_network_interface.vm.id]
  admin_username        = var.config.ssh.user
  custom_data           = var.vm.bastion ? base64encode(local.bastion_user_data) : null
  tags                  = local.tags

  admin_ssh_key {
    username   = var.config.ssh.user
    public_key = var.ssh_key
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.vm.id]
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = var.vm.disk_type
    disk_size_gb         = max(var.vm.disk_gb, 30)
  }

  source_image_reference {
    publisher = var.vm.image.publisher
    offer     = var.vm.image.offer
    sku       = var.vm.image.sku
    version   = "latest"
  }

  depends_on = [azurerm_role_assignment.role, azurerm_role_assignment.secret]
}

resource "azurerm_route" "nat" {
  count                  = var.vm.bastion ? 1 : 0
  name                   = "internet"
  resource_group_name    = var.resource_group
  route_table_name       = var.route_table
  address_prefix         = "0.0.0.0/0"
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = local.internal_ip
}

resource "azurerm_route" "to_peer" {
  for_each               = var.vm.bastion ? toset(var.peer_cidrs) : toset([])
  name                   = "to-${replace(replace(each.key, ".", "-"), "/", "-")}"
  resource_group_name    = var.resource_group
  route_table_name       = var.route_table
  address_prefix         = each.key
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = local.internal_ip
}
