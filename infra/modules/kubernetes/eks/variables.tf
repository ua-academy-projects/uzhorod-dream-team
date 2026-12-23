variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "kubernetes_version" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "security_group_ids" {
  type = list(string)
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
