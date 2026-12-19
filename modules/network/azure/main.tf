resource "azurerm_resource_group" "uzhoroddreamteam_rg" {
  name     = "${var.name}-rg"
  location = var.region
}

resource "azurerm_virtual_network" "main" {
  name                = "${var.name}-vpc"
  resource_group_name = azurerm_resource_group.uzhoroddreamteam_rg.name
  location            = var.region
  address_space       = [var.cidr]
}

resource "azurerm_subnet" "subnet" {
  for_each = var.subnets

  name                 = each.value.name
  resource_group_name  = azurerm_resource_group.uzhoroddreamteam_rg.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = [each.value.cidr]

  # the network security group applies to private endpoints too (the database: modules/firewall/azure)
  private_endpoint_network_policies = "Enabled"
}

# The address of the ingress of AKS: the Service of Traefik takes it (ansible role platform), AKS builds the load balancer.
# Here, not in modules/kubernetes: the security rules need it before the cluster.
resource "azurerm_public_ip" "ingress" {
  count = var.managed ? 1 : 0

  name                = "${var.name}-aks-ingress"
  location            = var.region
  resource_group_name = azurerm_resource_group.uzhoroddreamteam_rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"] # zone-redundant: Azure takes all three or a single one, whatever the zones of the nodes
}
