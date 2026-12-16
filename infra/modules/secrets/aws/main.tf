locals {
  tags = { app = var.config.prefix, managed-by = "terraform" }
}

resource "aws_secretsmanager_secret" "secret" {
  for_each = toset(var.secrets)
  name     = "${var.config.prefix}-${each.key}"
  tags     = local.tags

  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "db_password" {
  count                    = contains(var.secrets, "db-password") ? 1 : 0
  secret_id                = aws_secretsmanager_secret.secret["db-password"].id
  secret_string_wo         = var.db_password
  secret_string_wo_version = var.db_password_version
}
