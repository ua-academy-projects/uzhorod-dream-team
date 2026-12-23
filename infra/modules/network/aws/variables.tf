variable "name_prefix" {
  type = string
}

variable "zone" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "subnet_cidr" {
  type = string
}

variable "public_subnet_cidr" {
  type = string
}

variable "nat" {
  type = bool
}

variable "pod_cidr" {
  type    = string
  default = null
}

variable "node_subnets" {
  type    = map(string)
  default = {}
}
