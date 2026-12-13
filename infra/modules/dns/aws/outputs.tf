output "record_names" {
  description = "DNS record names created by this module."
  value       = { for key, record in aws_route53_record.role : key => record.fqdn }
}
