output "k3s_api_address" {
  description = "The private address of the k3s API (its load balancer, port 6443); null without a cluster"
  value       = one(concat([for lb in module.gcp : lb.api_address], [for lb in module.azure : lb.api_address]))
}
