variable "name_prefix" {
  type = string
}

variable "location" {
  type = string
}

variable "zone" {
  type = string
}

variable "vnet_cidr" {
  type = string
}

variable "subnet_cidr" {
  type = string
}

variable "nat" {
  type = bool
}

variable "apiserver_subnet_cidr" {
  type    = string
  default = null
}
