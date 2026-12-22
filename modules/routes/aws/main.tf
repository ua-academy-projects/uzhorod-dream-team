# Public subnets go out through the internet gateway, private ones through a NAT gateway.
# One NAT gateway (in the first public subnet) for the VPC: if its zone fails, the private subnets lose egress.

locals {
  nat_zone = sort(keys(var.public_subnet_ids))[0]
}

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = { Name = "${var.name}-nat" }
}

resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id     = var.public_subnet_ids[local.nat_zone]

  tags = { Name = "${var.name}-nat" }
}

resource "aws_route_table" "public" {
  vpc_id = var.vpc_id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = var.internet_gateway_id
  }

  tags = { Name = "${var.name}-public" }
}

# Every route of a table is in-line: the provider cannot mix in-line routes with aws_route on one table (each apply would remove
# the routes of the other kind). A database in another cloud: the private subnets send it to the bastion (Tailscale subnet
# router, source_dest_check off)
resource "aws_route_table" "private" {
  vpc_id = var.vpc_id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }

  dynamic "route" {
    for_each = toset(var.forward_cidrs)

    content {
      cidr_block           = route.key
      network_interface_id = var.forward_nic_id
    }
  }

  tags = { Name = "${var.name}-private" }
}

resource "aws_route_table_association" "public" {
  for_each = var.public_subnet_ids

  subnet_id      = each.value
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  for_each = var.private_subnet_ids

  subnet_id      = each.value
  route_table_id = aws_route_table.private.id
}

# The routes to a remote database were aws_route.forward: now in-line in aws_route_table.private. Forgotten, not destroyed: the
# route stays in AWS and the table takes it over
removed {
  from = aws_route.forward

  lifecycle {
    destroy = false
  }
}
