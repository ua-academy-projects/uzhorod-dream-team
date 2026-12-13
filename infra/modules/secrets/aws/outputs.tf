output "arns" {
  description = "Secrets Manager secret ARNs keyed by service."
  value       = { for k, v in aws_secretsmanager_secret.service : k => v.arn }
}
