variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "identities" {
  type        = object({ gcp = any, aws = any })
  description = "Workload identities by provider and VM name, from the iam module"
}

variable "network" {
  type        = any
  description = "Outputs of the network module"
}
