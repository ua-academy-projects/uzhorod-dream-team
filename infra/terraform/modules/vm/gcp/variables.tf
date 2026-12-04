variable "cfg" {
  type = object({
    name_prefix = string
    region      = string
    zone        = string
    mappings = object({
      gcp = object({
        regions    = map(object({ name = string, zones = map(string) }))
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

variable "service_accounts" {
  type = map(object({
    email = string
  }))
  description = "Mapper of VMs to their GCP service accounts"
}

variable "network" {
  type = object({
    network_id        = string
    bastion_subnet_id = string
    vms = map(object({
      subnet_id = string
      public_ip = string
    }))
    bastion_private_ip = string
    public_ips         = optional(map(string), null)
  })
  description = "Network outputs"
}

variable "tailscale_auth_key" {
  type        = string
  sensitive   = true
  description = "Single-use Tailscale auth key the bastion joins the tailnet with, from the tailscale module"
}
