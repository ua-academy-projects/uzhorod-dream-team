output "ips" {
  value       = merge(module.gcp[*].ips...)
  description = "Frontend IP of each load balancer by name"
}
