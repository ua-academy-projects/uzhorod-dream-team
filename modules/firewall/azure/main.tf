# Application security groups play the part of the GCP network tags: one per tag, a NIC joins the groups of its tags.
# One network security group with all the rules is attached to every subnet.
# Ports in config.json are "N" or "N-M", Azure takes both as they are.

resource "azurerm_application_security_group" "role" {
  for_each = toset([var.bastion_tag, var.node_tag, var.ingress_tag])

  name                = "${var.name}-${each.key}"
  location            = var.region
  resource_group_name = var.resource_group_name
}

resource "azurerm_network_security_group" "subnets" {
  name                = "${var.name}-nsg"
  location            = var.region
  resource_group_name = var.resource_group_name
}

resource "azurerm_subnet_network_security_group_association" "subnet" {
  for_each = var.subnet_ids

  subnet_id                 = each.value
  network_security_group_id = azurerm_network_security_group.subnets.id
}

# SSH to the bastion (GCP opens it for every VM because of IAP; Azure has no IAP)
resource "azurerm_network_security_rule" "bastion_ssh" {
  name                                       = "allow-ssh"
  priority                                   = 100
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = "Tcp"
  source_port_range                          = "*"
  destination_port_range                     = "22"
  source_address_prefixes                    = var.bastion_cidrs
  destination_application_security_group_ids = [azurerm_application_security_group.role[var.bastion_tag].id]
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.subnets.name
}

# Tailscale on the bastion: direct connections from the tailnet (without it everything goes through the DERP relays)
resource "azurerm_network_security_rule" "tailscale" {
  name                                       = "allow-tailscale"
  priority                                   = 110
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = "Udp"
  source_port_range                          = "*"
  destination_port_range                     = tostring(var.tailscale_port)
  source_address_prefix                      = "*"
  destination_application_security_group_ids = [azurerm_application_security_group.role[var.bastion_tag].id]
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.subnets.name
}

# SSH and API from the bastion to the nodes (also everything from the tailnet: the bastion source-NATs it)
resource "azurerm_network_security_rule" "bastion_to_nodes" {
  name                                       = "allow-bastion"
  priority                                   = 120
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = "Tcp"
  source_port_range                          = "*"
  destination_port_ranges                    = var.bastion_ports
  source_application_security_group_ids      = [azurerm_application_security_group.role[var.bastion_tag].id]
  destination_application_security_group_ids = [azurerm_application_security_group.role[var.node_tag].id]
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.subnets.name
}

# Traffic inside the cluster
resource "azurerm_network_security_rule" "cluster_tcp" {
  name                                       = "allow-cluster-tcp"
  priority                                   = 130
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = "Tcp"
  source_port_range                          = "*"
  destination_port_ranges                    = var.cluster_tcp_ports
  source_application_security_group_ids      = [azurerm_application_security_group.role[var.node_tag].id]
  destination_application_security_group_ids = [azurerm_application_security_group.role[var.node_tag].id]
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.subnets.name
}

# flannel VXLAN, wireguard
resource "azurerm_network_security_rule" "cluster_udp" {
  name                                       = "allow-cluster-udp"
  priority                                   = 140
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = "Udp"
  source_port_range                          = "*"
  destination_port_ranges                    = var.cluster_udp_ports
  source_application_security_group_ids      = [azurerm_application_security_group.role[var.node_tag].id]
  destination_application_security_group_ids = [azurerm_application_security_group.role[var.node_tag].id]
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.subnets.name
}

resource "azurerm_network_security_rule" "cluster_icmp" {
  name                                       = "allow-cluster-icmp"
  priority                                   = 150
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = "Icmp"
  source_port_range                          = "*"
  destination_port_range                     = "*"
  source_application_security_group_ids      = [azurerm_application_security_group.role[var.node_tag].id]
  destination_application_security_group_ids = [azurerm_application_security_group.role[var.node_tag].id]
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.subnets.name
}

# Health checks of the load balancers (internal and external)
resource "azurerm_network_security_rule" "health_check" {
  name                                       = "allow-lb-health"
  priority                                   = 160
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = "Tcp"
  source_port_range                          = "*"
  destination_port_ranges                    = var.health_check_ports
  source_address_prefix                      = "AzureLoadBalancer"
  destination_application_security_group_ids = [azurerm_application_security_group.role[var.node_tag].id]
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.subnets.name
}

# Clients of the external load balancer: passthrough, so the source is the real client address
resource "azurerm_network_security_rule" "ingress" {
  name                                       = "allow-ingress"
  priority                                   = 170
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = "Tcp"
  source_port_range                          = "*"
  destination_port_ranges                    = var.ingress_ports
  source_address_prefixes                    = var.ingress_source_ranges
  destination_application_security_group_ids = [azurerm_application_security_group.role[var.ingress_tag].id]
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.subnets.name
}

# A database in another cloud: the nodes send it to the bastion (route of the routes module), which forwards it into the
# tailnet. The destination is the database, not the bastion: by address, not by the group of the bastion.
resource "azurerm_network_security_rule" "forward" {
  count = length(var.forward_cidrs) > 0 ? 1 : 0

  name                                  = "allow-db-via-bastion"
  priority                              = 180
  direction                             = "Inbound"
  access                                = "Allow"
  protocol                              = "Tcp"
  source_port_range                     = "*"
  destination_port_range                = tostring(var.database_port)
  source_application_security_group_ids = [azurerm_application_security_group.role[var.node_tag].id]
  destination_address_prefixes          = var.forward_cidrs
  resource_group_name                   = var.resource_group_name
  network_security_group_name           = azurerm_network_security_group.subnets.name
}

# The private endpoint of the database (network policies on in the subnet, so this NSG applies to it): the nodes, or the
# bastion when the cluster is in another cloud (it source-NATs the traffic of the tailnet)
resource "azurerm_network_security_rule" "database" {
  count = length(var.database_cidrs) > 0 ? 1 : 0

  name                                  = "allow-db"
  priority                              = 190
  direction                             = "Inbound"
  access                                = "Allow"
  protocol                              = "Tcp"
  source_port_range                     = "*"
  destination_port_range                = tostring(var.database_port)
  source_application_security_group_ids = [azurerm_application_security_group.role[var.database_client].id]
  destination_address_prefixes          = var.database_cidrs
  resource_group_name                   = var.resource_group_name
  network_security_group_name           = azurerm_network_security_group.subnets.name
}

# Azure allows everything inside the VNet by default (AllowVnetInBound): without this the rules above would restrict nothing
resource "azurerm_network_security_rule" "deny_all" {
  name                        = "deny-all-inbound"
  priority                    = 4000
  direction                   = "Inbound"
  access                      = "Deny"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "*"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.subnets.name
}
