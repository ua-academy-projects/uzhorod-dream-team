locals {
  configuration = var.configuration
  placements = {
    for key, vm in local.configuration.instances : key => merge(vm, {
      cloud        = coalesce(try(vm.cloud, null), local.configuration.defaults.cloud)
      resource_key = coalesce(try(vm.resource_key, null), key)
    })
  }

  instances = { for key, vm in local.placements : key => merge(
    try(local.configuration.clouds[vm.cloud].compute.defaults, {}), vm, {
      image        = coalesce(try(vm.image, null), try(local.configuration.clouds[vm.cloud].compute.defaults.image, null), "INVALID")
      machine_type = coalesce(try(vm.machine_type, null), try(local.configuration.clouds[vm.cloud].compute.defaults.machine_type, null), "INVALID")
      region       = coalesce(try(vm.region, null), try(local.configuration.clouds[vm.cloud].region, null), "INVALID")
      zone = coalesce(try(vm.zone, null), try(local.configuration.clouds[vm.cloud].zone, null), try(
        merge(local.configuration.clouds[vm.cloud].network.public_subnets, local.configuration.clouds[vm.cloud].network.private_subnets)[try(vm.subnet, local.configuration.clouds[vm.cloud].compute.defaults.subnet)].zone,
      null), "INVALID")
      boot_disk = merge(
        { size_gb = 15, type = vm.cloud == "aws" ? "gp3" : "pd-standard" },
        try(local.configuration.clouds[vm.cloud].compute.defaults.boot_disk, {}),
        try(vm.boot_disk, {})
      )
      data_disks = { for name, disk in try(vm.data_disks, {}) : name => merge(
        { size_gb = 20, type = vm.cloud == "aws" ? "gp3" : "pd-standard" }, disk
      ) }
    }
  ) }
}

output "placements" {
  description = "VM placement identities with provider and resource key defaults resolved."
  value       = local.placements
}

output "instances" {
  description = "VM declarations normalized with provider defaults and general fallbacks."
  value       = local.instances
}
