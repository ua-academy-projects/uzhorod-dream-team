output "vpc_id" {
  value = aws_vpc.vpc.id
}

output "public_subnet_id" {
  value      = aws_subnet.public.id
  depends_on = [aws_internet_gateway.internet, aws_route_table_association.public]
}

output "private_subnet_id" {
  value = aws_subnet.private.id
}

output "private_route_table_id" {
  value = aws_route_table.private.id
}

output "zone" {
  value = aws_subnet.private.availability_zone
}

output "nat" {
  value = length(aws_nat_gateway.nat) > 0
}

output "eks_subnet_ids" {
  value      = [for z in sort(keys(aws_subnet.eks)) : aws_subnet.eks[z].id]
  depends_on = [aws_route.nat, aws_route_table_association.eks]
}

output "extra_cidrs" {
  value = aws_vpc_ipv4_cidr_block_association.pods[*].cidr_block
}
