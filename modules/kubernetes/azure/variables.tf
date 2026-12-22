variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "subnet_id" {
  description = "The private subnet (the nodes and the endpoint of the API), with its NAT gateway in place"
  type        = string
}

variable "node_asg_ids" {
  description = "Application security groups of the nodes; their rules must exist before the nodes"
  type        = list(string)
}

variable "identity" {
  description = "Identity of the cluster with its roles granted, and the Entra ID tenant of the administrators"
  type = object({
    id        = string
    tenant_id = string
  })
}

variable "ingress" {
  description = "Static public IP for the Service of Traefik"
  type = object({
    name    = string
    address = string
  })
}

variable "pod_cidr" {
  type = string
}

variable "service_cidr" {
  type = string
}

variable "maintenance_window" {
  description = "Checked in the root, the number of days in main.tf; start_utc is HH:MM. null: AKS upgrades at any time"
  type = object({
    days           = list(string)
    start_utc      = string
    duration_hours = number
  })
}

variable "deletion_protection" {
  type = bool
}

# no disk_type: AKS has no choice of it (the root refuses one in config.json)
variable "node_pools" {
  description = "Name => spec. null in machine_type or zones = a key that is not in providers.azure, in nodes_per_zone = not set (checked in main.tf)"
  type = map(object({
    machine_type   = string
    zones          = list(string)
    nodes_per_zone = number
    disk_size_gb   = number
  }))
}

variable "secure_boot" {
  type = bool
}

variable "container_metrics" {
  description = "config.json monitoring.cloud.container_metrics: Azure Monitor managed Prometheus on the cluster"
  type        = bool
}
