variable "name" {
  description = "Name prefix for EC2 instances and related resources."
  type        = string
}
variable "instances" {
  description = "Resolved EC2 VM settings keyed by VM resource key."
  type = map(object({
    name           = optional(string)
    image          = string
    instance_type  = string
    subnet         = string
    network_ip     = optional(string)
    public         = bool
    disk_size      = number
    groups         = optional(set(string), [])
    network_groups = optional(set(string), [])
    zone           = optional(string)
    region         = optional(string)
    boot_disk_type = optional(string, "gp3")
    data_disks = optional(map(object({
      type          = optional(string, "gp3")
      size_gb       = optional(number, 20)
      device_name   = optional(string, "/dev/sdf")
      mount_path    = optional(string)
      filesystem    = optional(string, "ext4")
      mount_options = optional(string, "defaults,nofail")
    })), {})
  }))
  validation {
    condition = alltrue([for vm in values(var.instances) :
      vm.disk_size >= 8 && floor(vm.disk_size) == vm.disk_size &&
      contains(["gp2", "gp3"], vm.boot_disk_type)
    ])
    error_message = "Root disks require integer disk_size >= 8 and gp2/gp3 type."
  }
  validation {
    condition = alltrue(flatten([for vm in values(var.instances) : [
      for disk in values(vm.data_disks) : disk.size_gb >= 1 && floor(disk.size_gb) == disk.size_gb &&
      contains(["gp2", "gp3"], disk.type) && can(regex("^/dev/sd[f-p]$", disk.device_name))
    ]]))
    error_message = "Data disks require integer size_gb >= 1, gp2/gp3 type and a device_name from /dev/sdf through /dev/sdp."
  }
  validation {
    condition = alltrue([for vm in values(var.instances) :
      length(distinct([for disk in values(vm.data_disks) : disk.device_name])) == length(vm.data_disks)
    ])
    error_message = "Data disk device names must be unique per VM; one disk can use the default /dev/sdf, additional disks need explicit device_name values."
  }
  validation {
    condition = alltrue([for vm in values(var.instances) :
      vm.region == null ? true : var.region != null && vm.region == var.region
    ])
    error_message = "VM region must match the AWS provider region passed to this module."
  }
}
variable "region" {
  description = "AWS provider region, used to validate optional per-VM region overrides."
  type        = string
  default     = null
}
variable "images" {
  description = "AWS AMI selectors keyed by the image alias used by each VM."
  type = map(object({
    owner_id     = string
    name_pattern = string
    architecture = string
  }))
}
variable "bastion_sg_id" {
  description = "Security group ID attached to the AWS bastion."
  type        = string
}
variable "router_enabled" {
  description = "Turn the bastion into a Tailscale subnet router for private intercloud traffic."
  type        = bool
}
variable "peer_cidr" {
  description = "GCP subnet CIDR reachable through the router; null without intercloud routing."
  type        = string
  default     = null
}
variable "intercloud_ports" {
  description = "Application ports allowed between the clouds."
  type        = set(number)
  default     = []
}
variable "network_cidrs" {
  description = "AWS private subnet CIDRs advertised by the router."
  type        = list(string)
}
variable "bastion" {
  description = "AWS bastion settings: instance type, image key, subnet, Tailscale auth secret and boot disk."
  type = object({
    machine_type     = string
    image            = string
    subnet           = string
    auth_secret_name = string
    boot_disk        = object({ size_gb = number, type = string })
  })
}
variable "subnet_ids" {
  description = "Subnet IDs keyed by subnet name from config.json."
  type        = map(string)
}
variable "security_group_ids" {
  description = "Security group IDs keyed by network group."
  type        = map(string)
}
variable "profiles" {
  description = "IAM instance profile names keyed by VM resource key."
  type        = map(string)
}
