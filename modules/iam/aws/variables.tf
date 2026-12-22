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
  description = "VM role => IAM of its account (config.json iam.roles); AWS uses aws_policies only"
  type = map(object({
    project      = optional(list(string), [])
    aws_policies = optional(list(string), [])
  }))
}

variable "ssh_user" {
  type = string
}

variable "public_key_path" {
  type = string
}

variable "managed" {
  description = "The managed cluster (EKS) is in AWS: the roles of the cluster, its nodes and its add-ons"
  type        = bool
  default     = false
}
