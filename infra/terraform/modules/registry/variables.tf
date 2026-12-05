variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "identities" {
  type        = object({ gcp = any, aws = any })
  description = "Workload identities by provider and VM name, from the iam module"
}

variable "topology" {
  type = object({
    vm_names = object({ gcp = list(string), aws = list(string) })
  })
  description = "Outputs of the topology module"
}
