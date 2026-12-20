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

# The six rules below (up to the ingress) are for k3s only (count), those of AKS are further down.

# SSH and API from the bastion to the nodes (also everything from the tailnet: the bastion source-NATs it)
resource "azurerm_network_security_rule" "bastion_to_nodes" {
  count = var.managed ? 0 : 1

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
  count = var.managed ? 0 : 1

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
  count = var.managed ? 0 : 1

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
  count = var.managed ? 0 : 1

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
  count = var.managed ? 0 : 1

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
  count = var.managed ? 0 : 1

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
# tailnet. The destination is the database, not the bastion: by address, not by the group of the bastion. The nodes of AKS are
# taken by their subnet: AKS accepts the group for its pools (node_network_profile), but their interfaces did not get it.
resource "azurerm_network_security_rule" "forward" {
  count = length(var.forward_cidrs) > 0 ? 1 : 0

  name                                  = "allow-db-via-bastion"
  priority                              = 180
  direction                             = "Inbound"
  access                                = "Allow"
  protocol                              = "Tcp"
  source_port_range                     = "*"
  destination_port_range                = tostring(var.database_port)
  source_address_prefix                 = var.managed ? var.private_cidr : null
  source_application_security_group_ids = var.managed ? null : [azurerm_application_security_group.role[var.node_tag].id]
  destination_address_prefixes          = var.forward_cidrs
  resource_group_name                   = var.resource_group_name
  network_security_group_name           = azurerm_network_security_group.subnets.name
}

# The private endpoint of the database (network policies on in the subnet, so this NSG applies to it): the nodes and the bastion,
# which source-NATs the traffic of the tailnet (a cluster in another cloud, the administrator). The nodes of AKS come in by
# allow-aks-nodes: the endpoint is in their subnet.
resource "azurerm_network_security_rule" "database" {
  count = length(var.database_cidrs) > 0 ? 1 : 0

  name                                  = "allow-db"
  priority                              = 190
  direction                             = "Inbound"
  access                                = "Allow"
  protocol                              = "Tcp"
  source_port_range                     = "*"
  destination_port_range                = tostring(var.database_port)
  source_application_security_group_ids = [for tag in var.database_clients : azurerm_application_security_group.role[tag].id]
  destination_address_prefixes          = var.database_cidrs
  resource_group_name                   = var.resource_group_name
  network_security_group_name           = azurerm_network_security_group.subnets.name
}

# AKS adds rules to the NSG of its own resource group only, while this one is on the subnet of its nodes and ends with a deny:
# what the cluster needs is opened here. The subnet instead of the group of the nodes: the private endpoint of the API is in it
# too. The pods (overlay) have addresses outside the VNet; leaving the cluster they take the one of their node.
locals {
  aks_rules = !var.managed ? {} : {
    # between the nodes, the nodes to the API
    nodes = { priority = 200, protocol = "*", ports = ["*"], from = [var.private_cidr], to = var.private_cidr }
    # Services, and the control plane to the webhooks
    nodes-pods = { priority = 210, protocol = "*", ports = ["*"], from = [var.private_cidr], to = var.pod_cidr }
    pods       = { priority = 220, protocol = "*", ports = ["*"], from = [var.pod_cidr], to = var.pod_cidr }
    # the API for the tailnet (the bastion source-NATs it); from = null: the group of the bastion
    bastion-api = { priority = 230, protocol = "Tcp", ports = ["443"], from = null, to = var.private_cidr }
    # the load balancer of AKS has a floating IP: the packet reaches the node with the public address as its destination
    ingress = { priority = 240, protocol = "Tcp", ports = var.ingress_ports, from = var.ingress_source_ranges, to = var.ingress_address }
    # health probes of the load balancer, on a port Kubernetes picks (externalTrafficPolicy: Local)
    lb = { priority = 250, protocol = "*", ports = ["*"], from = ["AzureLoadBalancer"], to = var.private_cidr }
  }
}

# One value goes into the singular attribute, several into the plural: "*" and the service tags are not allowed in a list
resource "azurerm_network_security_rule" "aks" {
  for_each = local.aks_rules

  name                                  = "allow-aks-${each.key}"
  priority                              = each.value.priority
  direction                             = "Inbound"
  access                                = "Allow"
  protocol                              = each.value.protocol
  source_port_range                     = "*"
  destination_port_range                = length(each.value.ports) == 1 ? each.value.ports[0] : null
  destination_port_ranges               = length(each.value.ports) > 1 ? each.value.ports : null
  source_address_prefix                 = try(length(each.value.from) == 1 ? each.value.from[0] : null, null)
  source_address_prefixes               = try(length(each.value.from) > 1 ? each.value.from : null, null)
  source_application_security_group_ids = each.value.from == null ? [azurerm_application_security_group.role[var.bastion_tag].id] : null
  destination_address_prefix            = each.value.to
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
