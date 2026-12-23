variable "name" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "zone" {
  type = string
}

variable "kubernetes_version" {
  type = string
}

variable "vnet_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "apiserver_subnet_id" {
  type = string
}

variable "pod_cidr" {
  type = string
}

variable "service_cidr" {
  type = string
}

variable "node_pool" {
  type = object({
    machine_type = string
    disk_type    = string
    disk_gb      = number
    count        = number
  })
}

variable "prefix" {
  type = string
}

variable "monitoring" {
  type = bool
}
