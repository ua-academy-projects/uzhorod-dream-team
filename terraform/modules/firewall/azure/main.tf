# One application security group per role: the Azure counterpart of GCP network
# tags and AWS security groups. network_flows become NSG rules between them.
resource "azurerm_application_security_group" "role" {
  for_each            = var.roles
  name                = "${var.name}-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group_name
}

locals {
  flow_rules = { for index, flow in var.flows : flow.name => merge(flow, { priority = 200 + index * 10 }) }
}

resource "azurerm_network_security_group" "vms" {
  name                = "${var.name}-vms"
  location            = var.location
  resource_group_name = var.resource_group_name
}

resource "azurerm_network_security_rule" "flow" {
  for_each                                   = local.flow_rules
  name                                       = "allow-${each.key}"
  priority                                   = each.value.priority
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = title(each.value.protocol)
  source_port_range                          = "*"
  destination_port_ranges                    = [for port in each.value.ports : tostring(port)]
  source_application_security_group_ids      = [for role in each.value.from : azurerm_application_security_group.role[role].id if contains(var.roles, role)]
  destination_application_security_group_ids = contains(each.value.to, "*") ? null : [for role in each.value.to : azurerm_application_security_group.role[role].id if contains(var.roles, role)]
  destination_address_prefix                 = contains(each.value.to, "*") ? var.vm_subnet : null
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.vms.name
}

# SSH to the bastion only from the operator addresses (none: no SSH from outside).
resource "azurerm_network_security_rule" "bastion_ssh" {
  count                                      = length(var.admin_cidrs) > 0 && contains(var.roles, "bastion") ? 1 : 0
  name                                       = "allow-operator-bastion-ssh"
  priority                                   = 100
  direction                                  = "Inbound"
  access                                     = "Allow"
  protocol                                   = "Tcp"
  source_port_range                          = "*"
  destination_port_range                     = tostring(var.bastion_ssh_port)
  source_address_prefixes                    = var.admin_cidrs
  destination_application_security_group_ids = [azurerm_application_security_group.role["bastion"].id]
  resource_group_name                        = var.resource_group_name
  network_security_group_name                = azurerm_network_security_group.vms.name
}

# The default AllowVnetInBound rule would let every VM reach every port of every
# other VM; only the flows above are allowed.
resource "azurerm_network_security_rule" "deny_vnet" {
  name                        = "deny-other-vnet-inbound"
  priority                    = 4000
  direction                   = "Inbound"
  access                      = "Deny"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "VirtualNetwork"
  destination_address_prefix  = "VirtualNetwork"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.vms.name
}

resource "azurerm_subnet_network_security_group_association" "vms" {
  subnet_id                 = var.vm_subnet_id
  network_security_group_id = azurerm_network_security_group.vms.id
}
