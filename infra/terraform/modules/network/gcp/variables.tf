variable "cfg" {
  type = object({
    provider = string
    region   = string
    mappings = object({
      gcp = object({
        regions = map(string)
      })
    })
    gcp = object({
      project_id   = string
      network_tier = optional(string, "STANDARD")
    })
    network = object({
      name = string
      subnets = map(map(object({
        cidr = string
        nat  = optional(bool, false)
      })))
      firewall_rules = map(object({
        source_groups   = optional(set(string), [])
        source_ranges   = optional(set(string), [])
        cloudflare_only = optional(bool, false)
        target_groups   = set(string)
        ports           = set(number)
      }))
    })
    vm = object({
      defaults = object({
        subnet    = string
        public_ip = optional(string, "none")
        gcp = optional(object({
          subnet    = optional(string)
          public_ip = optional(string)
        }), {})
      })
      instances = map(object({
        provider   = optional(string)
        subnet     = optional(string)
        public_ip  = optional(string)
        private_ip = string
        groups     = set(string)
      }))
    })
  })
}
