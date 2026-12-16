variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, region, zone, clouds.<cloud> (location, network, vms, iam), ssh, vms (defaults, bastion, instances), k3s and database (type, vm)"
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
        ip_index    = number
        cloud       = optional(string)
        size        = optional(string)
        disk_type   = optional(string)
        disk_gb     = optional(number)
        os          = optional(string)
        permissions = optional(list(string), [])
        secrets     = optional(list(string), [])
        k3s         = optional(string)
      }))
    })
    k3s = optional(object({
      api_nlb_ip_index = number
    }))
    database = object({
      type = string
      vm   = string
    })
  })

  validation {
    condition     = !contains(keys(var.config.vms.instances), "bastion")
    error_message = "config.json: \"bastion\" is the name of the bastion (built in every cloud from vms.bastion): give the VM another name."
  }

  validation {
    condition     = var.config.database.type != "vm" || var.config.database.vm == "" || contains(keys(var.config.vms.instances), var.config.database.vm)
    error_message = "config.json: database.vm must be one of vms.instances (or \"\" while no VM runs PostgreSQL)."
  }

  validation {
    condition = length(distinct(concat(
      [for vm in values(var.config.vms.instances) : vm.ip_index],
      [var.config.vms.bastion.ip_index],
      var.config.k3s == null ? [] : [var.config.k3s.api_nlb_ip_index],
    ))) == length(var.config.vms.instances) + 1 + (var.config.k3s == null ? 0 : 1)
    error_message = "config.json: every ip_index must be its own (vms.instances, vms.bastion, k3s.api_nlb_ip_index)."
  }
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
