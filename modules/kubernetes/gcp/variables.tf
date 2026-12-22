variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "network" {
  description = "networks.gcp of the network module; the nodes, the pods, the services (secondary ranges *_range_name) and the API are in the private subnet"
  type = object({
    id                  = string
    subnet_ids          = map(string)
    pods_range_name     = string
    services_range_name = string
  })
}

variable "authorized_cidrs" {
  description = "Master authorized networks: name => CIDR"
  type        = map(string)
}

variable "maintenance_window" {
  description = "Checked in the root; start_utc is HH:MM. null: GKE upgrades at any time"
  type = object({
    days           = list(string)
    start_utc      = string
    duration_hours = number
  })
}

variable "deletion_protection" {
  type = bool
}

variable "node_pools" {
  description = "Name => spec. null in machine_type, zones or disk_type = a key that is not in providers.gcp, in nodes_per_zone = not set (checked in main.tf)"
  type = map(object({
    machine_type   = string
    zones          = list(string)
    nodes_per_zone = number
    disk_size_gb   = number
    disk_type      = string
  }))
}

variable "node_tags" {
  type = list(string)
}

variable "secure_boot" {
  type = bool
}

variable "container_metrics" {
  description = "config.json monitoring.cloud.container_metrics: the paid packages kube state and cAdvisor/Kubelet with Managed Service for Prometheus"
  type        = bool
}
