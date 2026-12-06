variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "image_puller" {
  type        = object({ email = string })
  description = "GCP service account the k3s cluster pulls images with, from the iam module"
}

variable "topology" {
  type = object({
    vm_names = object({ gcp = list(string), aws = list(string) })
  })
  description = "Outputs of the topology module"
}
