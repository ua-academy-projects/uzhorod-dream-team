output "ips" {
  value = { for name, address in google_compute_address.lb : name => address.address }
}
