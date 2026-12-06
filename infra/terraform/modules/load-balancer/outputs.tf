output "ips" {
  value       = try(module.gcp[0].ips, {})
  description = "Frontend IP of each load balancer by name"
}
