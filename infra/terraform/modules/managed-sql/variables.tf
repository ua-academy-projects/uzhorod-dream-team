variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "network" {
  type        = any
  description = "Outputs of the network module"
}

variable "secrets" {
  type        = object({ gcp = any, aws = any })
  description = "Secrets by provider and name, from the secrets module"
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

variable "topology" {
  type = object({
    sql_provider = string
  })
  description = "Outputs of the topology module"
}
