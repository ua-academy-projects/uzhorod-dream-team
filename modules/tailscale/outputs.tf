output "authkey" {
  value     = tailscale_tailnet_key.bastion.key
  sensitive = true
}
