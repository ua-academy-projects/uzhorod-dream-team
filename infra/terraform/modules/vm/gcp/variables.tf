variable "cfg" {
  type = object({
    name_prefix = string
    provider    = string
    region      = string
    zone        = string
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
    network = object({
      subnets = map(map(object({
        cidr = string
      })))
    })
    tailscale = object({
      router_tag      = string
      auth_key_secret = string
    })
    bastion = optional(object({
      size   = optional(string)
      subnet = optional(string)
      boot_disk = optional(object({
        image   = optional(string)
        size_gb = optional(number)
        type    = optional(string)
      }), {})
    }), {})
    vm = object({
      defaults = object({
        size      = string
        subnet    = string
        public_ip = optional(string, "none")
        boot_disk = object({
          image   = string
          size_gb = number
          type    = string
        })
        gcp = optional(object({
          size      = optional(string)
          subnet    = optional(string)
          public_ip = optional(string)
          boot_disk = optional(object({
            image   = optional(string)
            size_gb = optional(number)
            type    = optional(string)
          }), {})
        }), {})
      })
      instances = map(object({
        provider   = optional(string)
        size       = optional(string)
        subnet     = optional(string)
        public_ip  = optional(string)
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
    network_id         = string
    subnet_ids         = map(string)
    bastion_private_ip = string
    public_ips         = optional(map(string), null)
  })
  description = "Network outputs"
}
