variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, region, zone, clouds.<cloud> (location, network, vms, iam), ssh, vms (defaults, bastion, instances), kubernetes and database (type, vm)"
  type = object({
    prefix        = string
    default_cloud = string
    region        = string
    zone          = string
    clouds        = any
    ssh = object({
      user         = string
      bastion_port = number
      key_file     = string
    })
    vms = object({
      defaults = object({
        size        = string
        disk_type   = string
        disk_gb     = number
        os          = string
        permissions = list(string)
      })
      bastion = object({
        ip_index  = number
        size      = optional(string)
        disk_type = optional(string)
        disk_gb   = optional(number)
        os        = optional(string)
      })
      instances = map(object({
        ip_index    = optional(number)
        cloud       = optional(string)
        size        = optional(string)
        disk_type   = optional(string)
        disk_gb     = optional(number)
        os          = optional(string)
        permissions = optional(list(string), [])
        secrets     = optional(list(string), [])
        kubernetes  = optional(string)
      }))
    })
    kubernetes = optional(object({
      managed          = bool
      api_nlb_ip_index = number
    }))
    database = object({
      type = string
      vm   = string
    })
  })
}

variable "secrets" {
  description = "cloud => { secret (its config.json name) => its id there } (modules/secrets): each VM grants itself access to its own"
  type        = map(map(string))
}

variable "networks" {
  description = "cloud => { network_id, subnet_id, ... } for every cloud with a network (modules/network; each cloud has its own extras): a bastion goes into each"
  type        = any
}

variable "firewall" {
  description = "cloud => what a VM gets so the firewall rules apply to it: { bastion, vm, k3s } (modules/firewall; GCP network tags, AWS security groups)"
  type        = map(map(list(string)))
}

variable "clusters" {
  description = "cloud => the name of its managed Kubernetes cluster (modules/kubernetes): a worker there is a node pool of it, not a VM"
  type        = map(string)
}
