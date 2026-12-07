output "secret_ids" {
  value = { for name, secret in aws_secretsmanager_secret.this : name => secret.arn }
}
