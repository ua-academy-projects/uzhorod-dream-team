variable "cfg" {
  type = object({
    gcp = object({
      project_id = string
    })
  })
}

variable "names" {
  type        = set(string)
  description = "Secrets to store"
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
