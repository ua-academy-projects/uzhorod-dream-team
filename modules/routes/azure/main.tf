# NAT gateway: internet egress for nodes without public IPs. No route tables needed, a subnet with a NAT gateway uses it by default.
resource "azurerm_public_ip" "nat" {
  name                = "${var.name}-nat-ip"
  location            = var.region
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_nat_gateway" "nat" {
  name                = "${var.name}-nat"
  location            = var.region
  resource_group_name = var.resource_group_name
  sku_name            = "Standard"
}

resource "azurerm_nat_gateway_public_ip_association" "nat" {
  nat_gateway_id       = azurerm_nat_gateway.nat.id
  public_ip_address_id = azurerm_public_ip.nat.id
}

resource "azurerm_subnet_nat_gateway_association" "subnet" {
  for_each = var.subnet_ids

  subnet_id      = each.value
  nat_gateway_id = azurerm_nat_gateway.nat.id
}

# A database in another cloud: the private subnet sends it to the bastion (Tailscale subnet router, IP forwarding on its NIC).
# The other traffic keeps the system routes (the NAT gateway for the internet).
resource "azurerm_route_table" "forward" {
  count = length(var.forward_cidrs) > 0 ? 1 : 0

  name                = "${var.name}-private"
  location            = var.region
  resource_group_name = var.resource_group_name
}

resource "azurerm_route" "forward" {
  for_each = toset(var.forward_cidrs)

  name                   = "via-bastion-${replace(replace(each.key, ".", "-"), "/", "-")}"
  resource_group_name    = var.resource_group_name
  route_table_name       = azurerm_route_table.forward[0].name
  address_prefix         = each.key
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = var.forward_ip
}

resource "azurerm_subnet_route_table_association" "forward" {
  for_each = length(var.forward_cidrs) > 0 ? var.subnet_ids : {}

  subnet_id      = each.value
  route_table_id = azurerm_route_table.forward[0].id
}
