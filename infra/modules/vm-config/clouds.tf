# Per-cloud views of the resolved VMs: what the compute modules and Ansible consume.
locals {
  gcp_instances = { for key, vm in local.instances : vm.resource_key => merge(vm, {
    name       = try(vm.name, "${key}-instance")
    network_ip = try(vm.network_ip, null)
    # Public VMs are reached only through their own rules, private ones also as internal-service.
    tags                   = concat(["${vm.role}-service"], try(vm.public_ip, false) ? [] : ["internal-service"])
    network_groups         = toset([vm.role])
    public_ip              = try(vm.public_ip, false)
    static_public_ip       = try(vm.static_public_ip, false)
    groups                 = try(vm.groups, [])
    attach_service_account = local.k3s_node_identity && contains(local.k3s_node_keys, vm.resource_key) ? true : try(local.placements[key].attach_service_account, try(local.gcp.compute.defaults.attach_service_account, true) && contains(local.services, vm.resource_key) && local.gcp_application_resources)
    boot_disk              = merge(vm.boot_disk, { image = vm.image })
    startup                = try(vm.startup, { type = "none" })
  }) if vm.cloud == "gcp" && vm.resource_key != "bastion" }

  gcp_bastion = contains(local.active_vm_clouds, "gcp") ? {
    bastion = {
      name                   = try(local.gcp.compute.bastion.name, "bastion-instance")
      auth_secret_id         = try(local.gcp.compute.bastion.auth_secret_id, null)
      machine_type           = local.gcp_bastion_resolved.machine_type
      region                 = local.gcp.region
      zone                   = local.gcp.zone
      network_ip             = local.gcp_bastion_resolved.network_ip
      tags                   = ["bastion-service", "internal-service"]
      public_ip              = false
      static_public_ip       = false
      attach_service_account = local.intercloud_enabled
      boot_disk              = merge(local.gcp_bastion_resolved.boot_disk, { image = local.gcp_bastion_resolved.image })
      data_disks             = {}
      startup = {
        type     = "bastion"
        ssh_port = local.configuration.ports.bastion_ssh
      }
    }
  } : {}

  aws_instances = { for key, vm in local.instances : vm.resource_key => merge(vm, {
    image          = vm.image
    instance_type  = vm.machine_type
    public         = try(vm.public_ip, false)
    disk_size      = vm.boot_disk.size_gb
    boot_disk_type = vm.boot_disk.type
    groups         = try(vm.groups, [])
    network_groups = toset([vm.role])
    # The subnet is authoritative for EC2 placement; an explicit zone is checked in the root.
    zone = coalesce(try(vm.zone, null), try(merge(local.aws.network.public_subnets, local.aws.network.private_subnets)[vm.subnet].zone, null), "INVALID")
  }) if vm.cloud == "aws" }

  # AWS bastion, as Ansible sees it; Terraform's AWS module builds the VM itself.
  aws_bastion = length(local.aws_instances) > 0 ? {
    bastion = {
      name         = "${local.aws.name}-bastion"
      machine_type = local.aws_bastion_resolved.machine_type
      region       = local.aws.region
      zone         = local.aws.network.private_subnets[local.bastion_config.aws.subnet].zone
      network_ip   = null
      public_ip    = false
      boot_disk    = local.aws_bastion_resolved.boot_disk
      data_disks   = {}
      startup      = { type = "bastion", ssh_port = local.configuration.ports.ssh }
    }
  } : {}

  azure = try(local.configuration.clouds.azure, null)
  azure_instances = { for key, vm in local.instances : vm.resource_key => {
    name         = try(vm.name, "${try(local.azure.name, "datamonitor")}-${vm.resource_key}")
    role         = vm.role
    machine_type = vm.machine_type
    image        = vm.image
    zone         = vm.zone
    network_ip   = vm.network_ip
    public_ip    = try(vm.public_ip, false)
    groups       = try(vm.groups, [])
    boot_disk    = vm.boot_disk
    data_disks   = vm.data_disks
  } if vm.cloud == "azure" }
  # The Azure bastion: SSH on its own port from the operator addresses, then a jump to the private VMs.
  azure_bastion = length(local.azure_instances) > 0 ? {
    name         = "${local.azure.name}-bastion"
    role         = "bastion"
    machine_type = local.azure_bastion_resolved.machine_type
    image        = local.azure_bastion_resolved.image
    zone         = try(local.azure.zone, null)
    network_ip   = local.azure_bastion_resolved.network_ip
    ssh_port     = local.azure_bastion_resolved.ssh_port
    boot_disk    = local.azure_bastion_resolved.boot_disk
  } : null
  gcp_load_balancer_addresses = { for name, lb in try(local.configuration.clouds.gcp.internal_load_balancers, {}) :
    name => try(cidrhost(local.configuration.clouds.gcp.network.subnet.cidr, lb.ip_index), "INVALID")
  }

  # Every fixed private address per cloud, to catch two things on one IP.
  gcp_fixed_ips = concat(
    [for vm in values(local.instances) : vm.network_ip if vm.cloud == "gcp" && vm.network_ip != null],
    local.gcp_bastion_resolved == null ? [] : [local.gcp_bastion_resolved.network_ip],
    values(local.gcp_load_balancer_addresses)
  )
  aws_fixed_ips = [for vm in values(local.instances) : vm.network_ip if vm.cloud == "aws" && vm.network_ip != null]
  azure_fixed_ips = concat(
    [for vm in values(local.instances) : vm.network_ip if vm.cloud == "azure" && vm.network_ip != null],
    local.azure_bastion_resolved == null ? [] : [local.azure_bastion_resolved.network_ip]
  )
  # Field set the Ansible roles read (compute.instances); the AWS addresses are
  # filled in by Ansible from the live EC2 inventory.
  ansible_gcp_fields = ["name", "machine_type", "region", "zone", "network_ip", "tags", "groups", "public_ip", "static_public_ip", "attach_service_account", "boot_disk", "data_disks", "startup"]
  ansible_aws_fields = ["name", "machine_type", "region", "zone", "network_ip", "groups", "public_ip", "boot_disk", "data_disks", "startup"]
}
