variable "cfg" {
  type = object({
    mappings = object({
      gcp = object({
        vm_sizes   = map(string)
        disk_types = map(string)
        images     = map(string)
      })
    })
    gcp = object({
      project_id   = string
      region       = string
      zone         = string
      network_tier = optional(string, "STANDARD")
    })
    vm = object({
      name_prefix = optional(string, "kyiv-air")
      deploy      = optional(bool, true)
      ssh_port    = optional(number, 222)
      bastion_ssh = optional(bool, false)
      instances = map(object({
        size       = optional(string, "micro")
        private_ip = string
        groups     = set(string)
        boot_disk = object({
          image   = optional(string, "ubuntu-26.04-minimal")
          size_gb = number
          type    = optional(string, "balanced")
        })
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
    subnetwork_id = string
    public_ips    = optional(map(string), null)
  })
  description = "Network outputs"
}
