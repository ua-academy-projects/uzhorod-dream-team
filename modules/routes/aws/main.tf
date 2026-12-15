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

resource "aws_route_table" "private" {
  vpc_id = var.vpc_id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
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

# A database in another cloud: the private subnets send it to the bastion (Tailscale subnet router, source_dest_check off)
resource "aws_route" "forward" {
  for_each = toset(var.forward_cidrs)

  route_table_id         = aws_route_table.private.id
  destination_cidr_block = each.key
  network_interface_id   = var.forward_nic_id
}
