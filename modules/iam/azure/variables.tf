variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "resource_group_id" {
  type = string
}

variable "managed" {
  description = "The managed cluster (AKS) is in Azure: create its identity and the roles"
  type        = bool
}

variable "ssh_user" {
  type = string
}

variable "public_key_path" {
  type = string
}
