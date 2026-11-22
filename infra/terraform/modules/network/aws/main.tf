resource "aws_vpc" "main" {
  cidr_block           = var.cfg.aws.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = var.cfg.name_prefix
  }
}

resource "aws_subnet" "subnets" {
  for_each = var.cfg.network.subnets.aws

  vpc_id            = aws_vpc.main.id
  cidr_block        = each.value.cidr
  availability_zone = local.zone

  tags = {
    Name = "${var.cfg.name_prefix}-${each.key}"
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = var.cfg.name_prefix
  }
}

resource "aws_route_table" "main" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = var.cfg.name_prefix
  }
}

resource "aws_route_table_association" "subnets" {
  for_each = aws_subnet.subnets

  subnet_id      = each.value.id
  route_table_id = aws_route_table.main.id
}
