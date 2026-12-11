variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "resource_group" {
  description = "The resource group (modules/network)"
  type        = string
}

variable "location" {
  description = "The Azure region (modules/network)"
  type        = string
}

variable "subnet_cidr" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "api_nlb_ip_index" {
  description = "The API's private IP = the subnet + this (cidrhost)"
  type        = number
}

variable "control_plane" {
  description = "Control plane node name => its network interface (modules/vm)"
  type        = map(string)
}
