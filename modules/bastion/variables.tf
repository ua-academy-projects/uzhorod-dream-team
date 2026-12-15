variable "name" {
  type = string
}

variable "bastions" {
  description = "Name => spec, one per cloud"
  type = map(object({
    cloud        = string
    role         = string
    zone         = string
    machine_type = string
    image        = string
    disk_size_gb = number
    disk_type    = string
    subnet       = string
    public_ip    = bool
    secure_boot  = bool
    tags         = list(string)
  }))
}

variable "networks" {
  type = any
}

variable "security_groups" {
  type    = map(string)
  default = {}
}

variable "application_security_groups" {
  description = "Azure: network tag => application security group id"
  type        = map(string)
  default     = {}
}

variable "access" {
  type = map(object({ user = string, public_key = string, key_name = optional(string) }))
}
