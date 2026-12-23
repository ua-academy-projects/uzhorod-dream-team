variable "config" {
  type = any
}

variable "bastion_specs" {
  type = any
}

variable "locations" {
  type = map(object({
    region = string
    zone   = string
  }))
}

variable "user_data" {
  type = map(string)
}

variable "network" {
  type = any
}

variable "routed_cidrs" {
  type = map(list(string))
}

variable "identity" {
  type    = any
  default = {}
}

variable "service_account" {
  type    = string
  default = null
}

variable "security_group_ids" {
  type    = list(string)
  default = []
}

variable "psa" {
  type = bool
}

variable "admin_user" {
  type = string
}

variable "ssh_public_key" {
  type = string
}
