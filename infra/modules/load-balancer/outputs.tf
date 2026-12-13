output "addresses" {
  description = "Private frontend IPv4 address of each internal load balancer, keyed by name."
  value       = { for name, address in google_compute_address.frontend : name => address.address }
}

output "backend_instances" {
  description = "Backend VM resource keys of each internal load balancer, keyed by name."
  value       = { for name, members in local.backends : name => sort(keys(members)) }
}
