variable "config" {
  description = "Shared configuration; this module selects its own settings."
  type = object({
    project_id = string
    zone       = string
    region     = string
    network    = object({ name = string, subnet = object({ cidr = string }) })
    database   = object({ provider = string, name = string })
    application = object({
      repo_url    = string
      repo_branch = string
      app_backend = string
    })
    compute = object({
      filter_unused_postgres = optional(bool, true)

      defaults = object({
        machine_type = string
        boot_disk = object({
          image   = string
          size_gb = number
          type    = string
        })
        public_ip              = optional(bool, false)
        attach_service_account = optional(bool, true)
      })
      instances = map(object({
        name                   = string
        zone                   = optional(string)
        region                 = optional(string)
        machine_type           = optional(string)
        network_ip             = optional(string)
        tags                   = optional(list(string), [])
        groups                 = optional(set(string), [])
        network_groups         = optional(set(string), [])
        public_ip              = optional(bool)
        static_public_ip       = optional(bool, false)
        attach_service_account = optional(bool)
        data_disks = optional(map(object({
          type          = optional(string, "pd-standard")
          size_gb       = optional(number, 20)
          mount_path    = optional(string)
          filesystem    = optional(string, "ext4")
          mount_options = optional(string, "defaults,nofail")
        })), {})
        boot_disk = optional(object({
          image   = optional(string)
          size_gb = optional(number)
          type    = optional(string)
        }), {})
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
    condition     = contains(["hybrid", "postgres"], var.config.application.app_backend)
    error_message = "application.app_backend must be hybrid or postgres."
  }
  validation {
    condition     = alltrue([for vm in values(var.config.compute.instances) : contains(["none", "bastion"], vm.startup.type)])
    error_message = "Only initial bastion SSH bootstrap is supported; applications are managed by Ansible."
  }
  validation {
    condition     = contains(["cloud_sql", "container"], var.config.database.provider)
    error_message = "database.provider must be cloud_sql or container."
  }
  validation {
    condition     = startswith(var.config.zone, "${var.config.region}-")
    error_message = "The Compute zone must belong to the configured region."
  }
  validation {
    condition = alltrue([for vm in values(var.config.compute.instances) :
      coalesce(vm.region, var.config.region) == var.config.region &&
      startswith(coalesce(vm.zone, var.config.zone), "${coalesce(vm.region, var.config.region)}-")
    ])
    error_message = "Each VM zone must belong to its region; this module uses one regional subnet, so VM regions must match config.region."
  }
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
    condition     = length(distinct(compact([for vm in values(var.config.compute.instances) : vm.network_ip]))) == length(compact([for vm in values(var.config.compute.instances) : vm.network_ip]))
    error_message = "Explicit Compute private IP addresses must be unique."
  }
  validation {
    condition = alltrue([for vm in values(var.config.compute.instances) : vm.network_ip == null ? true : try(
      cidrhost("${vm.network_ip}/${split("/", var.config.network.subnet.cidr)[1]}", 0) == cidrhost(var.config.network.subnet.cidr, 0), false
    )])
    error_message = "Every explicit Compute private IP must belong to network.subnet.cidr."
  }
  validation {
    condition = alltrue([for vm in values(var.config.compute.instances) :
      !vm.static_public_ip || coalesce(vm.public_ip, var.config.compute.defaults.public_ip)
    ])
    error_message = "A static public IP requires public_ip=true on the VM or in compute.defaults."
  }
  validation {
    condition = alltrue([for vm in values(var.config.compute.instances) :
      coalesce(vm.boot_disk.size_gb, var.config.compute.defaults.boot_disk.size_gb) >= 10 &&
      floor(coalesce(vm.boot_disk.size_gb, var.config.compute.defaults.boot_disk.size_gb)) == coalesce(vm.boot_disk.size_gb, var.config.compute.defaults.boot_disk.size_gb)
    ])
    error_message = "Boot disk sizes must be integers of at least 10 GB."
  }
  validation {
    condition     = alltrue([for vm in values(var.config.compute.instances) : vm.startup.ssh_port >= 1 && vm.startup.ssh_port <= 65535 && floor(vm.startup.ssh_port) == vm.startup.ssh_port])
    error_message = "Bootstrap SSH ports must be integers between 1 and 65535."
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
