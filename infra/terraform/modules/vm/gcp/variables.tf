variable "cfg" {
  type = object({
    region = string
    zone   = string
    mappings = object({
      gcp = object({
        regions    = map(string)
        zones      = map(string)
        vm_sizes   = map(string)
        disk_types = map(string)
        images     = map(string)
      })
    })
    gcp = object({
      project_id   = string
      network_tier = optional(string, "STANDARD")
    })
    vm = object({
      name_prefix      = optional(string, "kyiv-air")
      bastion_ssh_port = optional(number, 222)
      defaults = object({
        size   = string
        subnet = string
        boot_disk = object({
          image   = string
          size_gb = number
          type    = string
        })
      })
      instances = map(object({
        size       = optional(string)
        subnet     = optional(string)
        private_ip = string
        groups     = set(string)
        boot_disk = optional(object({
          image   = optional(string)
          size_gb = optional(number)
          type    = optional(string)
        }), {})
        data_disk = optional(object({
          size_gb = number
          type    = string
          name    = string
        }))
      }))
    })
    modes = object({
      postgres_only = bool
      managed_sql   = bool
    })
  })
}

variable "service_accounts" {
  type = map(object({
    email = string
  }))
  description = "Mapper of VMs to their GCP service accounts"
}

variable "network" {
  type = object({
    subnetwork_ids = map(string)
    public_ips     = optional(map(string), null)
  })
  description = "Network outputs"
}
