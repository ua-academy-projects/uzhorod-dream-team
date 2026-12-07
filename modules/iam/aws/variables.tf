variable "name" {
  type = string
}

variable "instances" {
  description = "VM name => { cloud, role }; the role (config.json instances.<name>.role) decides what the VM account gets"
  type = map(object({
    cloud = string
    role  = string
  }))
}

variable "roles" {
  description = "VM role => IAM roles of its account: on the project, on the artifacts, on every secret (config.json iam.roles)"
  type = map(object({
    project      = optional(list(string), [])
    artifacts    = optional(list(string), [])
    secrets      = optional(list(string), [])
    aws_policies = optional(list(string), [])
  }))
}

variable "secret_ids" {
  description = "Secret name => ARN (the secrets module); a role with secrets may read each of them"
  type        = map(string)
  default     = {}
}

variable "ssh_user" {
  type = string
}

variable "public_key_path" {
  type = string
}
