variable "cfg" {
  type = object({
    name_prefix = string
    region      = string
    zone        = string
    mappings = object({
      aws = object({
        regions    = map(object({ name = string, zones = map(string) }))
        vm_sizes   = map(string)
        disk_types = map(string)
        images     = map(string)
      })
    })
    aws = object({
      account_id = string
      key_pair   = string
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
  })
}

variable "vms" {
  type = map(object({
    size       = string
    subnet_id  = string
    public_ip  = string
    private_ip = string
    groups     = set(string)
    boot_disk = object({
      image   = string
      size_gb = number
      type    = string
    })
    data_disk = object({
      size_gb = number
      type    = string
      name    = string
    })
  }))
  description = "This cloud's VMs by name, with config defaults applied"
}

variable "bastion" {
  type = object({
    size = string
    boot_disk = object({
      image   = string
      size_gb = number
      type    = string
    })
  })
  description = "This cloud's bastion settings, with config defaults applied"
}

variable "identities" {
  type = map(object({
    instance_profile = string
  }))
  description = "Instance profiles of the VMs that have an IAM role, from the iam module"
}

variable "network" {
  type = object({
    vms = map(object({
      subnet_id = string
      public_ip = string
    }))
    security_group_ids           = map(string)
    public_ips                   = map(string)
    eip_allocation_ids           = map(string)
    bastion_network_interface_id = string
  })
  description = "Network outputs"
}

variable "tailscale_auth_key" {
  type        = string
  sensitive   = true
  description = "Single-use Tailscale auth key the bastion joins the tailnet with, from the tailscale module"
}
