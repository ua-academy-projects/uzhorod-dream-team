variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "subnet_id" {
  description = "Private subnet of the private endpoint"
  type        = string
}

variable "private_ip" {
  description = "Static address of the private endpoint (in the private subnet)"
  type        = string
}

variable "settings" {
  type = object({
    version             = number
    tier                = string
    zone                = string
    ha                  = bool
    backups             = bool
    disk_size_gb        = number
    database            = string
    user                = string
    peering_cidr        = string
    deletion_protection = bool
  })
}
