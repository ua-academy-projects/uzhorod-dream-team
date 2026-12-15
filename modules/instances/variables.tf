variable "clouds" {
  type = list(string)
}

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

variable "networks" {
  description = "Output networks of the network module"
  type        = any
}

variable "security_groups" {
  description = "AWS: network tag => security group id"
  type        = map(string)
  default     = {}
}

variable "application_security_groups" {
  description = "Azure: network tag => application security group id"
  type        = map(string)
  default     = {}
}

variable "access" {
  description = "Cloud => { user, public_key, key_name (AWS) }"
  type        = map(object({ user = string, public_key = string, key_name = optional(string) }))
}

variable "service_accounts" {
  description = "GCP: VM name => service account email; a VM that is not listed gets no account"
  type        = map(string)
  default     = {}
}

variable "instance_profiles" {
  description = "AWS: VM name => instance profile; a VM that is not listed gets none"
  type        = map(string)
  default     = {}
}
