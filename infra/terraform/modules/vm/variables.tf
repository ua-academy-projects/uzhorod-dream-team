variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "identities" {
  type        = any
  description = "Workload identities by VM name, from the iam module"
  default     = {}
}

variable "network" {
  type        = any
  description = "Outputs of the network module"
}
