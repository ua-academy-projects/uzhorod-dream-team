variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "payloads" {
  type        = map(string)
  description = "Map of secret names to their values. Only secrets being created or rotated need one; a missing value is stored as change_me, which Ansible rejects."
  sensitive   = true
  ephemeral   = true
  default     = {}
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

variable "principals" {
  type        = map(string)
  description = "GCP IAM principals of the services' Kubernetes service accounts, from the iam module"
}
