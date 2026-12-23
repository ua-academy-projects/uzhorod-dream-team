variable "name_prefix" {
  type = string
}

variable "key" {
  type = string
}

variable "spec" {
  type = object({
    role         = string
    ip           = string
    machine_type = string
    image        = string
    disk_type    = string
    disk_gb      = number
  })
}

variable "zone" {
  type = string
}

variable "subnetwork_id" {
  type = string
}

variable "user_data" {
  type = string
}

variable "service_account" {
  type    = string
  default = null
}
