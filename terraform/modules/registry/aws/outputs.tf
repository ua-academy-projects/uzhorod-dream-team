output "arns" {
  description = "ECR repository ARNs keyed by service."
  value       = { for k, v in aws_ecr_repository.service : k => v.arn }
}
output "urls" {
  description = "ECR repository URLs keyed by service."
  value       = { for k, v in aws_ecr_repository.service : k => v.repository_url }
}
