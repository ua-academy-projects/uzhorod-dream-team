resource "aws_secretsmanager_secret" "service" {
  for_each                = var.services
  name                    = "${var.name}/${each.key}/env"
  recovery_window_in_days = 30
  lifecycle { prevent_destroy = true }
}
