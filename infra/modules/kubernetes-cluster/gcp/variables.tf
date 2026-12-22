variable "cluster" {
  description = "The managed cluster from modules/vm-config (kubernetes block, words translated)."
  type = object({
    name                = string
    version             = string
    namespace           = string
    deletion_protection = optional(bool, false)
    control_plane_cidr  = string
    maintenance_window = optional(object({
      days           = list(string)
      start_utc      = string
      duration_hours = number
    }))
    node_access = object({
      permissions = set(string)
      secrets     = set(string)
    })
    node_pools = map(object({
      machine_type = string
      count        = number
      zones        = optional(list(string))
      disk         = object({ size_gb = number, type = string })
    }))
  })
}

variable "project_id" {
  description = "GCP project."
  type        = string
}

variable "zone" {
  description = "Zone of the zonal cluster (cheaper than regional; the free tier covers one zonal cluster)."
  type        = string
}

variable "network_id" {
  description = "VPC of the nodes."
  type        = string
}

variable "subnet_id" {
  description = "Node subnet, with the pod and service secondary ranges."
  type        = string
}

variable "subnet_cidr" {
  description = "Node subnet CIDR: the bastion lives there, and only it may reach the private API."
  type        = string
}

variable "range_names" {
  description = "Names of the pod and service secondary ranges on the subnet."
  type        = object({ pods = string, services = string })
}

variable "repository" {
  description = "Artifact Registry repository the nodes pull from."
  type        = object({ location = string, name = string })
}

variable "secret_ids" {
  description = "Secret Manager secret ID per service, for the workload identity."
  type        = map(string)
}
