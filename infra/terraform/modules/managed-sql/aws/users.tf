locals {
  migration_password = var.cfg.managed_sql.secrets.migration_password
}

ephemeral "aws_secretsmanager_secret_version" "migration" {
  secret_id = var.secrets[local.migration_password].arn
}
