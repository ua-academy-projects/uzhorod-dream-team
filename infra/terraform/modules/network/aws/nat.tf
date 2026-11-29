locals {
  nat_subnets = { for name, subnet in var.cfg.network.subnets.aws : name => subnet if subnet.nat }
  nat_enabled = length(local.nat_subnets) > 0
}

resource "aws_nat_gateway" "main" {
  count = local.nat_enabled ? 1 : 0

  vpc_id            = aws_vpc.main.id
  availability_mode = "regional"
  connectivity_type = "public"

  tags = {
    Name = "${var.cfg.name_prefix}-nat"
  }

  depends_on = [aws_internet_gateway.main]
}

resource "aws_route_table" "nat" {
  count = local.nat_enabled ? 1 : 0

  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.cfg.name_prefix}-nat"
  }
}

resource "aws_route" "nat" {
  count = local.nat_enabled ? 1 : 0

  route_table_id         = aws_route_table.nat[0].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.main[0].id
}

resource "aws_route" "remote_nat" {
  for_each = local.nat_enabled ? var.remote_cidrs : {}

  route_table_id         = aws_route_table.nat[0].id
  destination_cidr_block = each.value
  network_interface_id   = aws_network_interface.bastion.id
}
