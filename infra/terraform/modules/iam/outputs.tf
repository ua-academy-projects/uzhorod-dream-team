output "identities" {
  value = {
    gcp = try(module.gcp[0].identities, {})
    aws = try(module.aws[0].identities, {})
  }
}

output "principals" {
  value       = try(module.gcp[0].principals, {})
  description = "GCP IAM principal of each service's Kubernetes service account, by service name"
}

output "image_puller" {
  value       = try(module.gcp[0].image_puller, null)
  description = "GCP service account whose key the k3s cluster pulls images with"
}
