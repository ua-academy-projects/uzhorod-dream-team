resource "aws_secretsmanager_secret" "service" {
  for_each                = var.secret_names
  name                    = each.value
  recovery_window_in_days = 30
  lifecycle { prevent_destroy = true }
}
