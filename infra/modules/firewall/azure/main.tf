locals {
  tailnet = "100.64.0.0/10"
  b       = var.bastion
  peers   = var.peer_cidrs
  nodes   = concat([var.subnet_cidr], local.peers)
  admin   = concat([local.tailnet], local.b != null ? ["${local.b.ip}/32"] : [])

  rules = merge(
    local.b != null && try(local.b.ssh, false) ? {
      bastion-ssh = { priority = 100, protocol = "Tcp", sources = var.common.admin_cidrs, destination = local.b.ip, ports = [tostring(var.common.ssh_port)] }
    } : {},
    local.b != null ? {
      bastion-tailscale = { priority = 110, protocol = "Udp", sources = ["*"], destination = local.b.ip, ports = [tostring(var.common.udp_port)] }
    } : {},
    local.b != null ? {
      bastion-forward = { priority = 120, protocol = "*", sources = [var.subnet_cidr], destination = "*", ports = ["*"] }
    } : {},
    {
      admin-ssh       = { priority = 130, protocol = "Tcp", sources = local.admin, destination = var.subnet_cidr, ports = ["22"] }
      deny-vnet-other = { priority = 4000, protocol = "*", sources = ["VirtualNetwork"], destination = "VirtualNetwork", ports = ["*"], access = "Deny" }
    },
    var.managed && var.pod_cidr != null ? {
      admin-api           = { priority = 140, protocol = "Tcp", sources = local.admin, destination = var.apiserver_cidr, ports = ["443"] }
      aks-nodes           = { priority = 150, protocol = "*", sources = [var.subnet_cidr], destination = var.subnet_cidr, ports = ["*"] }
      aks-pods            = { priority = 155, protocol = "*", sources = [var.pod_cidr], destination = var.subnet_cidr, ports = ["*"] }
      aks-pod-to-pod      = { priority = 156, protocol = "*", sources = [var.pod_cidr], destination = var.pod_cidr, ports = ["*"] }
      aks-apiserver-nodes = { priority = 157, protocol = "*", sources = [var.apiserver_cidr], destination = var.subnet_cidr, ports = ["*"] }
      aks-apiserver-pods  = { priority = 158, protocol = "*", sources = [var.apiserver_cidr], destination = var.pod_cidr, ports = ["*"] }
    } : {},
    !var.managed ? {
      admin-api   = { priority = 140, protocol = "Tcp", sources = local.admin, destination = var.subnet_cidr, ports = ["6443"] }
      k3s-nodes   = { priority = 150, protocol = "Tcp", sources = local.nodes, destination = var.subnet_cidr, ports = ["10250"] }
      k3s-flannel = { priority = 155, protocol = "Udp", sources = local.nodes, destination = var.subnet_cidr, ports = ["8472"] }
      k3s-api     = { priority = 160, protocol = "Tcp", sources = local.nodes, destination = var.subnet_cidr, ports = ["6443"] }
      k3s-etcd    = { priority = 170, protocol = "Tcp", sources = local.nodes, destination = var.subnet_cidr, ports = ["2379-2380"] }
    } : {},
  )
}

resource "azurerm_network_security_rule" "rule" {
  for_each = local.rules

  name                        = each.key
  resource_group_name         = var.resource_group_name
  network_security_group_name = var.nsg_name
  priority                    = each.value.priority
  direction                   = "Inbound"
  access                      = try(each.value.access, "Allow")
  protocol                    = each.value.protocol
  source_port_range           = "*"
  source_address_prefix       = length(each.value.sources) == 1 ? each.value.sources[0] : null
  source_address_prefixes     = length(each.value.sources) > 1 ? each.value.sources : null
  destination_address_prefix  = each.value.destination
  destination_port_range      = length(each.value.ports) == 1 ? each.value.ports[0] : null
  destination_port_ranges     = length(each.value.ports) > 1 ? each.value.ports : null
}
