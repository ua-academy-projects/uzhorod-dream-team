variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "admin_ip" {
  type        = string
  description = "Public IP address or CIDR allowed to reach the bastion over SSH"
  sensitive   = true
  nullable    = false
}
