variable "clouds" {
  description = "The cloud of the managed cluster, empty for k3s"
  type        = list(string)
}

variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "gcp_region" {
  type = string
}

variable "networks" {
  description = "Output networks of the network module"
  type        = any
}

variable "authorized_cidrs" {
  description = "Who may reach the private API besides the nodes and the pods: name => CIDR (the bastion of the cloud of the cluster)"
  type        = map(string)
}

variable "settings" {
  description = "From config.json kubernetes.managed (null for k3s); maintenance_window null = the cloud decides"
  type = object({
    maintenance_window = object({
      days           = list(string)
      start_utc      = string
      duration_hours = number
    })
    deletion_protection = bool
  })
}

variable "node_pools" {
  description = "Name => spec with provider values (local.node_pools of the root)"
  type = map(object({
    machine_type   = string
    zones          = list(string)
    nodes_per_zone = number
    disk_size_gb   = number
    disk_type      = string
  }))
}

variable "node_tags" {
  description = "Network tags of the nodes"
  type        = list(string)
}

variable "secure_boot" {
  type = bool
}
