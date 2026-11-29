output "auth_keys" {
  value       = { for cloud, key in tailscale_tailnet_key.bastion : cloud => key.key }
  sensitive   = true
  description = "Single-use bastion auth keys by cloud"
}
