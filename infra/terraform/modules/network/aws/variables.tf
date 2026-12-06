variable "cfg" {
  type = object({
    name_prefix = string
    aws = object({
      vpc_cidr = string
    })
    region = string
    zone   = string
    mappings = object({
      aws = object({
        regions = map(object({ name = string, zones = map(string) }))
      })
    })
    network = object({
      subnets = object({
        aws = map(object({
          cidr = string
          nat  = optional(bool, false)
          zone = optional(string)
        }))
      })
      firewall_rules = map(object({
        source_groups = optional(set(string), [])
        source_ranges = optional(set(string), [])
        target_groups = set(string)
        ports         = set(number)
        protocol      = optional(string, "tcp")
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
  description = "CIDRs reachable through the bastion: the tailnet (key tailnet) and the subnets of the other active clouds (keys <provider>-<subnet>)"
}

variable "vms" {
  type = map(object({
    subnet     = string
    public_ip  = string
    private_ip = string
    groups     = set(string)
  }))
  description = "This cloud's VMs by name, with config defaults applied"
}

variable "bastion" {
  type = object({
    subnet = string
  })
  description = "This cloud's bastion settings, with config defaults applied"
}
