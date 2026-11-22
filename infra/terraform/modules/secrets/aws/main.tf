resource "aws_secretsmanager_secret" "secret" {
  for_each = var.names

  name                    = "${var.cfg.name_prefix}/${each.value}"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "secret" {
  for_each = var.names

  secret_id                = aws_secretsmanager_secret.secret[each.value].id
  secret_string_wo         = lookup(var.payloads, each.value, "change_me")
  secret_string_wo_version = lookup(var.revisions, each.value, 1)
}
