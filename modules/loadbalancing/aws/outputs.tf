output "api_address" {
  description = "DNS name of the internal balancer: public DNS, resolves to its private addresses"
  value       = aws_lb.api.dns_name
}

output "ingress_address" {
  value = aws_lb.ingress.dns_name
}
