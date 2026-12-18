locals {
  name = var.config.prefix
  tags = { app = var.config.prefix, managed-by = "terraform" }

  sources = concat([var.network.subnet_cidr, var.network.public_subnet], var.peer_cidrs)
  ports   = concat(var.internal_ports, var.k3s ? ["6443", "2379-2380", "10250"] : [])
}

resource "azurerm_network_security_group" "bastion" {
  name                = "${local.name}-bastion"
  resource_group_name = var.resource_group
  location            = var.location
  tags                = local.tags

  security_rule {
    name                       = "ssh-from-you"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefixes    = var.ssh_allowed_cidrs
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = tostring(var.config.ssh.bastion_port)
  }

  security_rule {
    name                       = "nat-from-private"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "*"
    source_address_prefix      = var.network.subnet_cidr
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "*"
  }
}

resource "azurerm_network_security_group" "vm" {
  name                = "${local.name}-vm"
  resource_group_name = var.resource_group
  location            = var.location
  tags                = local.tags

  security_rule {
    name                       = "ssh-from-bastion"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = var.network.public_subnet
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "22"
  }

  security_rule {
    name                       = "icmp"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Icmp"
    source_address_prefixes    = local.sources
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "*"
  }

  dynamic "security_rule" {
    for_each = length(local.ports) > 0 ? [1] : []
    content {
      name                       = "internal"
      priority                   = 120
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_address_prefixes    = local.sources
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_ranges    = local.ports
    }
  }

  dynamic "security_rule" {
    for_each = var.k3s ? [1] : []
    content {
      name                       = "k3s-flannel"
      priority                   = 130
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Udp"
      source_address_prefix      = var.network.subnet_cidr
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "8472"
    }
  }

  dynamic "security_rule" {
    for_each = var.k3s ? [1] : []
    content {
      name                       = "k3s-health-checks"
      priority                   = 140
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_address_prefix      = "AzureLoadBalancer"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "6443"
    }
  }

  dynamic "security_rule" {
    for_each = var.aks_pods_cidr == null ? [] : [1]
    content {
      name                       = "aks-cluster"
      priority                   = 150
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "*"
      source_address_prefixes    = [var.network.subnet_cidr, var.aks_pods_cidr]
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "*"
    }
  }

  security_rule {
    name                       = "deny-the-rest"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_address_prefix      = "VirtualNetwork"
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "bastion" {
  subnet_id                 = var.subnets.public
  network_security_group_id = azurerm_network_security_group.bastion.id
}

resource "azurerm_subnet_network_security_group_association" "vm" {
  subnet_id                 = var.subnets.private
  network_security_group_id = azurerm_network_security_group.vm.id
}
