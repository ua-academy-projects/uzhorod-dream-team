output "secrets" {
  value = {
    for name, secret in aws_secretsmanager_secret.secret :
    name => {
      arn  = secret.arn
      name = secret.name
    }
  }
}
