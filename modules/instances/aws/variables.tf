variable "name" {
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
  description = "Kind => zone => subnet id"
  type        = map(map(string))
}

variable "security_groups" {
  description = "Network tag => security group id"
  type        = map(string)
}

variable "access" {
  type = map(object({ user = string, public_key = string, key_name = optional(string) }))
}

variable "instance_profiles" {
  description = "VM name => instance profile; a VM that is not listed gets none"
  type        = map(string)
  default     = {}
}
