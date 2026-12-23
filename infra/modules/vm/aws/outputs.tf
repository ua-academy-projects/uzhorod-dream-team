output "vm" {
  value = {
    name        = local.name
    internal_ip = var.spec.ip
    self_link   = null
  }
}
