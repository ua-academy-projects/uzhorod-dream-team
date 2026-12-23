variable "config" {
  type = any
}

variable "vm_specs" {
  type = map(object({
    cloud = string
    role  = string
  }))
}

variable "identity" {
  type = map(object({
    cloud        = string
    id           = string
    principal_id = string
    client_id    = string
  }))
  default = {}
}

variable "service_accounts" {
  type = map(string)
}
