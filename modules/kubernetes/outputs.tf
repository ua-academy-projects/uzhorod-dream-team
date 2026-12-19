output "cluster" {
  description = <<-EOT
    The managed cluster (null for k3s):
      { name, location, api_address (private; Azure: a public name of it), issuer (OIDC, of the ServiceAccount tokens), ingress_address (static),
        ingress_address_name }
  EOT
  value       = one(concat(module.gcp[*].cluster, module.azure[*].cluster))
}
