variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "identities" {
  type        = object({ gcp = any, aws = any })
  description = "Workload identities by provider and VM name, from the iam module"
}

variable "payloads" {
  type        = map(string)
  description = "Map of secret names to their values"
  sensitive   = true
  ephemeral   = true
  default     = {}
}

variable "revisions" {
  type        = map(number)
  description = "Map of secret names to their current version number"
  default     = {}
}
