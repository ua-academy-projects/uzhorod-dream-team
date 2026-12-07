# AWS Secrets Manager: the secrets and, for those that have a value, its current version.
# No recovery window: a deleted secret is gone at once, so `tofu destroy` + `apply` can create it again under the same name.

resource "aws_secretsmanager_secret" "this" {
  for_each = toset(var.names)

  name                    = each.key
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "this" {
  for_each = nonsensitive(toset(keys(var.values)))

  secret_id     = aws_secretsmanager_secret.this[each.key].id
  secret_string = var.values[each.key]

  lifecycle {
    precondition {
      condition     = contains(var.names, each.key)
      error_message = "A value is given for secret ${each.key}, which is not in config.json secrets."
    }
  }
}
