variable "name" {
  type = string
}

variable "project_id" {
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
  description = "Role of a VM => project roles of its account (config.json iam.roles)"
  type = map(object({
    project = optional(list(string), [])
  }))
}

variable "ssh_user" {
  type = string
}

variable "public_key_path" {
  type = string
}
