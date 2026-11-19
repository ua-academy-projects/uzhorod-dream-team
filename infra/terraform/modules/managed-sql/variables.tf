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
  type        = any
  description = "Workload identities by VM name, from the iam module"
  default     = {}
}

variable "revisions" {
  type        = map(number)
  description = "Map of secret names to their current version number"
  default     = {}
}
