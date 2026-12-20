variable "cloud" {
  description = "Cloud of the database (managed_db.cloud)"
  type        = string
}

variable "enabled" {
  type = bool
}

variable "name" {
  type = string
}

variable "gcp_region" {
  type = string
}

variable "networks" {
  description = "Output networks of the network module"
  type        = any
}

variable "client_security_groups" {
  description = "AWS: tag => security group that may connect to the database (the bastion, and the nodes unless the cluster is in another cloud)"
  type        = map(string)
  default     = {}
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


variable "private_ip" {
  description = "Azure: static address of the private endpoint, in the private subnet"
  type        = string
  default     = null
}
