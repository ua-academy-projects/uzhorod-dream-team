variable "name_prefix" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "keys" {
  type = set(string)
}

variable "vault" {
  type = bool
}
