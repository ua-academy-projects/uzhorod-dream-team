output "arns" { value = { for k, v in aws_secretsmanager_secret.service : k => v.arn } }
