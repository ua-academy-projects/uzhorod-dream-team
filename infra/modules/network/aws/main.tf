locals {
  name = "${var.config.prefix}-vpc"
  tags = { app = var.config.prefix, managed-by = "terraform" }
}

resource "aws_vpc" "vpc" {
  cidr_block           = var.network.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = merge(local.tags, { Name = local.name })

  lifecycle {
    precondition {
      condition     = var.account_id != ""
      error_message = "config.json puts something in AWS, but AWS is not set up: put AWS_ADMIN_PROFILE in infra/bootstrap/bootstrap.env, run bootstrap.sh, source terraform.env."
    }
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.vpc.id
  tags   = merge(local.tags, { Name = local.name })
}

resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.vpc.id
  cidr_block        = var.network.public_subnet
  availability_zone = var.zone
  tags              = merge(local.tags, { Name = "${local.name}-public" })
}

resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.vpc.id
  cidr_block        = var.network.subnet_cidr
  availability_zone = var.zone
  tags              = merge(local.tags, { Name = "${local.name}-private" })
}

resource "aws_subnet" "database" {
  vpc_id            = aws_vpc.vpc.id
  cidr_block        = var.network.database_subnet
  availability_zone = var.database_zone
  tags              = merge(local.tags, { Name = "${local.name}-database" })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.vpc.id
  tags   = merge(local.tags, { Name = "${local.name}-public" })

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.vpc.id
  tags   = merge(local.tags, { Name = "${local.name}-private" })
}

resource "aws_route_table_association" "private" {
  for_each       = { private = aws_subnet.private.id, database = aws_subnet.database.id }
  subnet_id      = each.value
  route_table_id = aws_route_table.private.id
}
