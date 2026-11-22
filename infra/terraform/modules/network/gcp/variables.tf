variable "cfg" {
  type = object({
    name_prefix = string
    provider    = string
    region      = string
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
      subnets = map(map(object({
        cidr = string
        nat  = optional(bool, false)
      })))
      firewall_rules = map(object({
        source_groups = optional(set(string), [])
        source_ranges = optional(set(string), [])
        target_groups = set(string)
        ports         = set(number)
      }))
    })
    bastion = optional(object({
      subnet = optional(string)
    }), {})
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

variable "group_ranges" {
  type        = map(list(string))
  description = "Source CIDRs by group: VM private IPs per VM group, plus the cloudflare group"
}

variable "remote_cidrs" {
  type        = map(string)
  description = "Subnet CIDRs of the other active clouds, reachable through the bastion, keyed by <provider>-<subnet>"
}
