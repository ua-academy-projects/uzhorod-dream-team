variable "common" {
  type = object({
    name_prefix = string
    admin_cidrs = list(string)
    ssh_port    = number
    udp_port    = number
  })
}

variable "bastion" {
  type = object({
    ip  = string
    ssh = bool
  })
  default = null
}

variable "subnet_cidr" {
  type = string
}

variable "peer_cidrs" {
  type = list(string)
}

variable "network_id" {
  type = string
}

variable "psa_cidr" {
  type    = string
  default = null
}

variable "managed" {
  type    = bool
  default = false
}
