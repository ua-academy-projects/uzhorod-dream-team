variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "instances" {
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

variable "subnet_ids" {
  type = map(string)
}

variable "application_security_groups" {
  description = "Network tag => application security group id"
  type        = map(string)
}

variable "access" {
  type = map(object({ user = string, public_key = string, key_name = optional(string) }))
}
