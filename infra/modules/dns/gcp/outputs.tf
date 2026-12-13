output "record_names" {
  description = "DNS record names created by this module."
  value       = { for key, record in google_dns_record_set.role : key => record.name }
}
