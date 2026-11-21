variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "network" {
  type        = any
  description = "Outputs of the network module"
}

variable "secrets" {
  type        = any
  description = "Outputs of the secrets module"
}

variable "identities" {
  type        = object({ gcp = any, aws = any })
  description = "Workload identities by provider and VM name, from the iam module"
}

variable "revisions" {
  type        = map(number)
  description = "Map of secret names to their current version number"
  default     = {}
}
