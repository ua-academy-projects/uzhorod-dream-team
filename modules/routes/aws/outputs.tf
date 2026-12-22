# Not simply the ids of the subnets: whoever takes them (EKS) waits until they have their way out (NAT) and the route to a
# remote database. The private route table holds both and serves every private subnet
output "private_subnet_ids" {
  value = { for zone, a in aws_route_table_association.private : zone => a.subnet_id }

  depends_on = [aws_route_table.private]
}
