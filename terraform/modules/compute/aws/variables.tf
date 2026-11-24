variable "name" { type = string }
variable "instances" {
  type = map(object({
    name           = optional(string)
    ami            = string
    instance_type  = string
    subnet         = string
    public         = bool
    disk_size      = number
    zone           = optional(string)
    region         = optional(string)
    boot_disk_type = optional(string, "gp3")
    data_disks = optional(map(object({
      type        = optional(string, "gp3")
      size_gb     = optional(number, 20)
      device_name = optional(string, "/dev/sdf")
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
variable "subnet_ids" { type = map(string) }
variable "security_group_ids" { type = map(string) }
variable "profiles" { type = map(string) }
