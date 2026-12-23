variable "config" {
  type = any
}

variable "vm_specs" {
  type = map(object({
    cloud        = string
    role         = string
    ip           = string
    machine_type = string
    image        = string
    disk_type    = string
    disk_gb      = number
  }))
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

variable "identity" {
  type    = any
  default = {}
}

variable "service_accounts" {
  type    = map(string)
  default = {}
}

variable "security_group_ids" {
  type    = map(list(string))
  default = {}
}

variable "admin_user" {
  type = string
}

variable "ssh_public_key" {
  type = string
}
