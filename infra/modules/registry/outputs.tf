output "gcp_url" {
  description = "GCP: Artifact Registry repository URL, or null."
  value       = try(module.gcp[0].url, null)
}

output "gcp_repository" {
  description = "GCP: repository location and name, or null."
  value       = try(module.gcp[0].repository, null)
}

output "aws_arns" {
  description = "AWS: ECR repository ARN per service, or empty."
  value       = try(module.aws[0].arns, {})
}

output "aws_urls" {
  description = "AWS: ECR repository URL per service, or empty."
  value       = try(module.aws[0].urls, {})
}

output "azure_id" {
  description = "Azure container registry ID, or null."
  value       = try(module.azure[0].id, null)
}
output "azure_login_server" {
  description = "Azure container registry host, or null."
  value       = try(module.azure[0].login_server, null)
}
