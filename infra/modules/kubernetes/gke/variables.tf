variable "project_id" {
  type = string
}

variable "name" {
  type = string
}

variable "zone" {
  type = string
}

variable "kubernetes_version" {
  type = string
}

variable "network_id" {
  type = string
}

variable "subnetwork_id" {
  type = string
}

variable "pods_range_name" {
  type = string
}

variable "services_range_name" {
  type = string
}

variable "authorized_networks" {
  type = list(string)
}

variable "node_service_account" {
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
