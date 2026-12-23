resource "aws_vpc_ipv4_cidr_block_association" "pods" {
  count = var.pod_cidr != null ? 1 : 0

  vpc_id     = aws_vpc.vpc.id
  cidr_block = var.pod_cidr
}

resource "aws_subnet" "eks" {
  for_each = var.node_subnets

  vpc_id                  = aws_vpc_ipv4_cidr_block_association.pods[0].vpc_id
  cidr_block              = each.value
  availability_zone       = each.key
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-eks-${each.key}"
  }
}

resource "aws_route_table_association" "eks" {
  for_each = aws_subnet.eks

  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}
