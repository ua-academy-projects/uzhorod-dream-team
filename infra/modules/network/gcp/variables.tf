variable "name_prefix" {
  type = string
}

variable "region" {
  type = string
}

variable "subnet_cidr" {
  type = string
}

variable "psa_cidr" {
  type = string
}

variable "psa" {
  type = bool
}

variable "addresses" {
  type = map(string)
}

variable "secondary_ranges" {
  type    = map(string)
  default = {}
}
