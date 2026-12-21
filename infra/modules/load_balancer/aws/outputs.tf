output "api_address" {
  value = cidrhost(var.subnet_cidr, var.api_nlb_ip_index)
}
