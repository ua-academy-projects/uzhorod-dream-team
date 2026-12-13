variable "config" {
  description = "Shared configuration; this module selects its own settings."
  type = object({
    project_id = string
    network    = object({ name = string, subnet = object({ cidr = string }) })
    # VMs come fully resolved from modules/vm-config: no defaults are applied here.
    compute = object({
      instances = map(object({
        name                   = string
        zone                   = string
        region                 = string
        machine_type           = string
        network_ip             = optional(string)
        tags                   = optional(list(string), [])
        groups                 = optional(set(string), [])
        network_groups         = optional(set(string), [])
        public_ip              = bool
        static_public_ip       = optional(bool, false)
        attach_service_account = bool
        data_disks = optional(map(object({
          type          = optional(string, "pd-standard")
          size_gb       = optional(number, 20)
          mount_path    = optional(string)
          filesystem    = optional(string, "ext4")
          mount_options = optional(string, "defaults,nofail")
        })), {})
        boot_disk = object({
          image   = string
          size_gb = number
          type    = string
        })
        startup = optional(object({
          type     = string
          ssh_port = optional(number, 22)
          ip_https = optional(bool, false)
        }), { type = "none" })
      }))
      bastion = optional(any)
    })
  })
  validation {
    condition = alltrue(flatten([for vm in values(var.config.compute.instances) : [
      for key, disk in vm.data_disks : disk.size_gb >= 10 && floor(disk.size_gb) == disk.size_gb &&
      contains(["pd-standard", "pd-balanced", "pd-ssd"], disk.type) &&
      can(regex("^[a-z]([-a-z0-9]*[a-z0-9])?$", "${vm.name}-${key}")) && length("${vm.name}-${key}") <= 63
    ]]))
    error_message = "Data disks require integer size_gb >= 10, a supported pd-standard/pd-balanced/pd-ssd type, and a valid combined VM/disk name (at most 63 characters)."
  }
  validation {
    condition     = length(distinct([for vm in values(var.config.compute.instances) : vm.name])) == length(var.config.compute.instances)
    error_message = "Compute instance names must be unique."
  }
  validation {
    condition = alltrue([for vm in values(var.config.compute.instances) :
      !vm.static_public_ip || vm.public_ip
    ])
    error_message = "A static public IP requires public_ip=true."
  }
  validation {
    condition = alltrue([for vm in values(var.config.compute.instances) :
      vm.boot_disk.size_gb >= 10 && floor(vm.boot_disk.size_gb) == vm.boot_disk.size_gb
    ])
    error_message = "Boot disk sizes must be integers of at least 10 GB."
  }
}
variable "subnet_id" {
  description = "Subnetwork every VM is attached to."
  type        = string
}
variable "service_account_emails" {
  description = "Service account emails keyed by VM resource key, for VMs that attach one."
  type        = map(string)
}
variable "router_enabled" {
  description = "Turn the bastion into a Tailscale subnet router for private intercloud traffic."
  type        = bool
}
variable "router_secret_id" {
  description = "Secret Manager secret ID (a name, not the value) holding the Tailscale auth key."
  type        = string
  default     = null
}
variable "network_cidr" {
  description = "GCP subnet CIDR advertised by the router."
  type        = string
  default     = null
}
