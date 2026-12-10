output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.main.id
}
output "public_subnet_ids" {
  description = "Public subnet IDs keyed by subnet name."
  value       = { for k, v in aws_subnet.public : k => v.id }
}
output "private_subnet_ids" {
  description = "Private subnet IDs keyed by subnet name."
  value       = { for k, v in aws_subnet.private : k => v.id }
}
output "route_table_ids" {
  description = "Route table IDs keyed by \"public\"/\"private\"."
  value       = { public = aws_route_table.public.id, private = aws_route_table.private.id }
}
