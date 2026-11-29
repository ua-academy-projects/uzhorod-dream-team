resource "aws_secretsmanager_secret" "tailscale_auth_key" {
  name                    = var.cfg.tailscale.auth_key_secret
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "tailscale_auth_key" {
  secret_id     = aws_secretsmanager_secret.tailscale_auth_key.id
  secret_string = var.tailscale_auth_key
}
