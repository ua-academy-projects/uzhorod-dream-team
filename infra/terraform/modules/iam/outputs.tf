output "identities" {
  value = {
    gcp = merge(module.gcp[*].identities...)
    aws = merge(module.aws[*].identities...)
  }
}

output "principals" {
  value       = merge(module.gcp[*].principals...)
  description = "GCP IAM principal of each service's Kubernetes service account, by service name"
}

output "image_puller" {
  value       = one(module.gcp[*].image_puller)
  description = "GCP service account whose key the k3s cluster pulls images with"
}
