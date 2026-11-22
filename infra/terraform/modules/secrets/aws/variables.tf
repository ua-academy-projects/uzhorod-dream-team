variable "name_prefix" {
  type        = string
  description = "Prefix of the secret names and the role policy name"
}

variable "names" {
  type        = set(string)
  description = "Secrets to store"
}

variable "vm_secrets" {
  type        = map(set(string))
  description = "Secrets each VM may read, by VM name"
}

variable "roles" {
  type        = map(object({ role_name = string }))
  description = "VM roles used to grant secret access"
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
