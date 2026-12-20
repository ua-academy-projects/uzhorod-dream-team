variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  description = "Private subnets (at least two zones)"
  type        = list(string)
}

variable "client_security_groups" {
  description = "Tag => security group that may connect"
  type        = map(string)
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
