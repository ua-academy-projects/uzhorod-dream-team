variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, region, zone, clouds.<cloud> (location, network, vms, iam), ssh, vms (defaults, bastion, instances) and database (type, vm)"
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
        size          = string
        disk_type     = string
        disk_gb       = number
        os            = string
        cloud_logging = bool
        permissions   = list(string)
      })
      bastion = object({
        ip_index  = number
        size      = optional(string)
        disk_type = optional(string)
        disk_gb   = optional(number)
        os        = optional(string)
      })
      instances = map(object({
        ip_index      = number
        cloud         = optional(string)
        size          = optional(string)
        disk_type     = optional(string)
        disk_gb       = optional(number)
        os            = optional(string)
        cloud_logging = optional(bool)
        permissions   = optional(list(string), [])
        secrets       = optional(list(string), [])
        k3s           = optional(string)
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
    condition = length(distinct(concat(
      [for vm in values(var.config.vms.instances) : vm.ip_index],
      [var.config.vms.bastion.ip_index],
      var.config.k3s == null ? [] : [var.config.k3s.api_nlb_ip_index],
    ))) == length(var.config.vms.instances) + 1 + (var.config.k3s == null ? 0 : 1)
    error_message = "config.json: every ip_index must be its own (vms.instances, vms.bastion, k3s.api_nlb_ip_index)."
  }

  validation {
    condition     = var.config.database.type != "vm" || var.config.database.vm == "" || contains(keys(var.config.vms.instances), var.config.database.vm)
    error_message = "config.json: database.vm must be one of vms.instances (or \"\" while no VM runs PostgreSQL)."
  }

  validation {
    condition     = alltrue([for vm in values(var.config.vms.instances) : vm.k3s == null ? true : contains(["control_plane", "worker"], vm.k3s)])
    error_message = "config.json: a VM's \"k3s\" is \"control_plane\" or \"worker\"."
  }

  validation {
    condition     = length([for vm in values(var.config.vms.instances) : vm if vm.k3s != null]) == 0 ? true : length([for vm in values(var.config.vms.instances) : vm if vm.k3s == "control_plane"]) % 2 == 1
    error_message = "config.json: the k3s cluster needs an odd number of VMs with \"k3s\": \"control_plane\" (1, 3, 5: etcd keeps a majority)."
  }

  validation {
    condition     = length(distinct([for vm in values(var.config.vms.instances) : coalesce(vm.cloud, var.config.default_cloud) if vm.k3s != null])) <= 1
    error_message = "config.json: the VMs with \"k3s\" must all be in one cloud."
  }

  validation {
    condition     = length([for vm in values(var.config.vms.instances) : vm if vm.k3s != null]) == 0 ? true : var.config.k3s != null
    error_message = "config.json: VMs with \"k3s\" need the section k3s (version, api_nlb_ip_index, nginx_image)."
  }

  validation {
    condition = alltrue([
      for vm in values(var.config.vms.instances) : !coalesce(vm.cloud_logging, var.config.vms.defaults.cloud_logging)
      || contains(concat(var.config.vms.defaults.permissions, vm.permissions), "write_logs")
    ])
    error_message = "config.json: a VM with cloud_logging needs the permission \"write_logs\" (in its permissions or in vms.defaults.permissions)."
  }

  validation {
    condition = alltrue([
      for vm in values(var.config.vms.instances) :
      can(var.config.clouds[coalesce(vm.cloud, var.config.default_cloud)].vms.sizes[coalesce(vm.size, var.config.vms.defaults.size)])
    ])
    error_message = "config.json: a size of vms is not in clouds.<its cloud>.vms.sizes."
  }

  validation {
    condition = alltrue([
      for cloud in distinct(concat([var.config.default_cloud], [for vm in values(var.config.vms.instances) : coalesce(vm.cloud, var.config.default_cloud)])) :
      can(var.config.clouds[cloud].vms.sizes[coalesce(var.config.vms.bastion.size, var.config.vms.defaults.size)])
    ])
    error_message = "config.json: vms.bastion.size is not in clouds.<cloud>.vms.sizes of a cloud in use (every cloud in use gets a bastion)."
  }

  validation {
    condition = alltrue([
      for vm in values(var.config.vms.instances) :
      can(var.config.clouds[coalesce(vm.cloud, var.config.default_cloud)].vms.disk_types[coalesce(vm.disk_type, var.config.vms.defaults.disk_type)])
    ])
    error_message = "config.json: a disk_type of vms is not in clouds.<its cloud>.vms.disk_types."
  }

  validation {
    condition = alltrue([
      for vm in values(var.config.vms.instances) :
      can(var.config.clouds[coalesce(vm.cloud, var.config.default_cloud)].vms.os[coalesce(vm.os, var.config.vms.defaults.os)])
    ])
    error_message = "config.json: an os of vms is not in clouds.<its cloud>.vms.os."
  }

  validation {
    condition = alltrue([
      for vm in values(var.config.vms.instances) : alltrue([
        for permission in concat(var.config.vms.defaults.permissions, vm.permissions) :
        can(var.config.clouds[coalesce(vm.cloud, var.config.default_cloud)].iam.permissions[permission])
      ])
    ])
    error_message = "config.json: a permission of vms is not in clouds.<its cloud>.iam.permissions."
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
