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
  availability_zone = var.cfg.mappings.aws.regions[var.cfg.region].zones[coalesce(each.value.zone, var.cfg.zone)]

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

  tags = {
    Name = var.cfg.name_prefix
  }
}

resource "aws_route_table_association" "subnets" {
  for_each = aws_subnet.subnets

  subnet_id      = each.value.id
  route_table_id = var.cfg.network.subnets.aws[each.key].nat ? aws_route_table.nat[0].id : aws_route_table.main.id
}
