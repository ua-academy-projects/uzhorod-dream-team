output "gcp_record_names" {
  description = "GCP DNS record names, or empty when GCP DNS is not configured."
  value       = var.gcp_config == null ? {} : module.gcp[0].record_names
}

output "aws_record_names" {
  description = "AWS DNS record names, or empty when AWS DNS is not configured."
  value       = var.aws_config == null ? {} : module.aws[0].record_names
}
