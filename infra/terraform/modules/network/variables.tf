variable "cfg" {
  type = object({
    gcp = object({
      project_id   = string
      region       = string
      network_tier = optional(string, "STANDARD")
    })
    network = object({
      name        = string
      subnet_cidr = string
      enable_nat  = optional(bool, true)
      firewall_rules = map(object({
        source_groups   = optional(set(string), [])
        source_ranges   = optional(set(string), [])
        cloudflare_only = optional(bool, false)
        target_groups   = set(string)
        ports           = set(number)
      }))
    })
    vm = object({
      ssh_port = optional(number, 222)
      instances = map(object({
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
