locals {
  name = "${var.config.prefix}-k3s"
}

resource "azurerm_lb" "api" {
  name                = "${local.name}-api"
  resource_group_name = var.resource_group
  location            = var.location
  sku                 = "Standard"

  frontend_ip_configuration {
    name                          = "api"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Static"
    private_ip_address            = cidrhost(var.subnet_cidr, var.api_nlb_ip_index)
  }
}

resource "azurerm_lb_backend_address_pool" "control_plane" {
  name            = "control-plane"
  loadbalancer_id = azurerm_lb.api.id
}

resource "azurerm_network_interface_backend_address_pool_association" "control_plane" {
  for_each                = var.control_plane
  network_interface_id    = each.value
  ip_configuration_name   = "primary"
  backend_address_pool_id = azurerm_lb_backend_address_pool.control_plane.id
}

resource "azurerm_lb_probe" "api" {
  name            = "api"
  loadbalancer_id = azurerm_lb.api.id
  protocol        = "Tcp"
  port            = 6443
}

resource "azurerm_lb_rule" "api" {
  name                           = "api"
  loadbalancer_id                = azurerm_lb.api.id
  frontend_ip_configuration_name = "api"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.control_plane.id]
  probe_id                       = azurerm_lb_probe.api.id
  protocol                       = "Tcp"
  frontend_port                  = 6443
  backend_port                   = 6443
}
