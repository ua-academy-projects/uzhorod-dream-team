variable "cfg" {
  type = object({
    region = string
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
      subnets = object({
        gcp = map(object({
          cidr   = string
          egress = string
        }))
      })
      firewall_rules = map(object({
        source_groups   = optional(set(string), [])
        source_ranges   = optional(set(string), [])
        cloudflare_only = optional(bool, false)
        target_groups   = set(string)
        ports           = set(number)
      }))
    })
    vm = object({
      bastion_ssh_port = optional(number, 222)
      defaults = object({
        subnet = string
      })
      instances = map(object({
        subnet     = optional(string)
        private_ip = string
        groups     = set(string)
        public_ip  = optional(bool, false)
      }))
    })
  })
}


variable "admin_ip" {
  type        = string
  description = "Public IP address or CIDR allowed to reach the bastion over SSH"
  sensitive   = true
  nullable    = false
}
