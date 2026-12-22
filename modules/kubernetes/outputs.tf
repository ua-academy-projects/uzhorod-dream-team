output "cluster" {
  description = <<-EOT
    The managed cluster (null for k3s):
      { id (of the cloud: GKE path, ARN, Azure resource id), name, location, api_address (private; Azure, AWS: a public name of it), issuer (OIDC, of the ServiceAccount tokens), ingress_address (static),
        ingress_address_name }
  EOT
  value       = one(concat(module.gcp[*].cluster, module.aws[*].cluster, module.azure[*].cluster))
}
