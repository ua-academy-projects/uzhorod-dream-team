variable "clouds" {
  type = list(string)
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

variable "forward" {
  description = "In the VPC of `cloud`: route `cidrs` from the private subnet to the bastion (`ip`; AWS: its network interface `nic_id`)"
  type = object({
    cloud  = string
    cidrs  = list(string)
    ip     = optional(string)
    nic_id = optional(string)
  })
}
