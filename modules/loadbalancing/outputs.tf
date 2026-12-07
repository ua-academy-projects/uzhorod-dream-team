output "api_address" {
  description = "Address of the internal load balancer (k8s API): a static IP in GCP, a DNS name in AWS"
  value       = one(concat(module.gcp[*].api_address, module.aws[*].api_address))
}

output "ingress_address" {
  description = "Address of the external load balancer (ingress): an IP in GCP, a DNS name in AWS"
  value       = one(concat(module.gcp[*].ingress_address, module.aws[*].ingress_address))
}
