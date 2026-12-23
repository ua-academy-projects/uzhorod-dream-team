variable "name_prefix" {
  type = string
}

variable "spec" {
  type = object({
    ip           = string
    machine_type = string
    image        = string
    disk_type    = string
    disk_gb      = number
  })
}

variable "region" {
  type = string
}

variable "zone" {
  type = string
}

variable "user_data" {
  type = string
}

variable "network_id" {
  type = string
}

variable "network_name" {
  type = string
}

variable "subnetwork_id" {
  type = string
}

variable "routed_cidrs" {
  type = list(string)
}

variable "psa_peering" {
  type    = string
  default = null
}

variable "service_account" {
  type    = string
  default = null
}

variable "psa" {
  type = bool
}
