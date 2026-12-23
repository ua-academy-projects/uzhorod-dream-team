variable "config" {
  type = any
}

variable "clouds_used" {
  type = set(string)
}

variable "network" {
  type = any
}

variable "bastion_specs" {
  type = map(object({
    ip  = string
    ssh = bool
  }))
}

variable "subnets" {
  type = map(string)
}

variable "peer_node_cidrs" {
  type = map(list(string))
}

variable "psa_cidr" {
  type    = string
  default = null
}

variable "kubernetes" {
  type    = any
  default = { type = "k3s" }
}
