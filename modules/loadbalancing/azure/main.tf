# Two Standard load balancers (TCP passthrough), as in GCP. Backends are the NICs of the VMs.
# Health probes come from the AzureLoadBalancer service tag, the firewall module allows it.
# The rules do not SNAT outbound traffic: egress stays on the NAT gateway (routes module).

# INTERNAL LB: static address in front of the k8s API (control planes)
# A backend cannot reliably reach itself through this address (no hairpin in Azure): only the workers register at it,
# the servers join a peer directly (ansible role k3s)

resource "azurerm_lb" "api" {
  name                = "${var.name}-api"
  location            = var.region
  resource_group_name = var.resource_group_name
  sku                 = "Standard"

  frontend_ip_configuration {
    name                          = "api"
    subnet_id                     = var.subnet_ids["private"]
    private_ip_address_allocation = "Static"
    private_ip_address            = var.internal.address
  }
}

resource "azurerm_lb_backend_address_pool" "api" {
  name            = "${var.name}-api"
  loadbalancer_id = azurerm_lb.api.id
}

resource "azurerm_network_interface_backend_address_pool_association" "api" {
  for_each = { for name, s in var.servers : name => s if s.role == var.internal.role }

  network_interface_id    = each.value.nic_id
  ip_configuration_name   = "internal" # the name in the instances module
  backend_address_pool_id = azurerm_lb_backend_address_pool.api.id
}

resource "azurerm_lb_probe" "api" {
  name                = "${var.name}-api"
  loadbalancer_id     = azurerm_lb.api.id
  protocol            = "Tcp"
  port                = var.internal.health_check_port
  interval_in_seconds = 10
  number_of_probes    = 3
}

resource "azurerm_lb_rule" "api" {
  for_each = toset(var.internal.ports)

  name                           = "${var.name}-api-${each.key}"
  loadbalancer_id                = azurerm_lb.api.id
  protocol                       = "Tcp"
  frontend_ip_configuration_name = "api"
  frontend_port                  = tonumber(each.key)
  backend_port                   = tonumber(each.key)
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.api.id]
  probe_id                       = azurerm_lb_probe.api.id
  disable_outbound_snat          = true
}

# EXTERNAL LB: public address in front of the ingress (worker nodes).
# TLS is not terminated here: Traefik and cert-manager do it in the cluster, and the client address reaches the node.

resource "azurerm_public_ip" "ingress" {
  name                = "${var.name}-ingress-ip"
  location            = var.region
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_lb" "ingress" {
  name                = "${var.name}-ingress"
  location            = var.region
  resource_group_name = var.resource_group_name
  sku                 = "Standard"

  frontend_ip_configuration {
    name                 = "ingress"
    public_ip_address_id = azurerm_public_ip.ingress.id
  }
}

resource "azurerm_lb_backend_address_pool" "ingress" {
  name            = "${var.name}-ingress"
  loadbalancer_id = azurerm_lb.ingress.id
}

resource "azurerm_network_interface_backend_address_pool_association" "ingress" {
  for_each = { for name, s in var.servers : name => s if s.role == var.external.role }

  network_interface_id    = each.value.nic_id
  ip_configuration_name   = "internal" # the name in the instances module
  backend_address_pool_id = azurerm_lb_backend_address_pool.ingress.id
}

resource "azurerm_lb_probe" "ingress" {
  name                = "${var.name}-ingress"
  loadbalancer_id     = azurerm_lb.ingress.id
  protocol            = "Tcp"
  port                = var.external.health_check_port
  interval_in_seconds = 10
  number_of_probes    = 3
}

resource "azurerm_lb_rule" "ingress" {
  for_each = toset(var.external.ports)

  name                           = "${var.name}-ingress-${each.key}"
  loadbalancer_id                = azurerm_lb.ingress.id
  protocol                       = "Tcp"
  frontend_ip_configuration_name = "ingress"
  frontend_port                  = tonumber(each.key)
  backend_port                   = tonumber(each.key)
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.ingress.id]
  probe_id                       = azurerm_lb_probe.ingress.id
  disable_outbound_snat          = true
}
