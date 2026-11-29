variable "cfg" {
  type = object({
    provider = string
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
        aws = optional(object({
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
    managed_sql = optional(object({
      provider = optional(string)
    }), {})
  })
  description = "Deployment config"
}
