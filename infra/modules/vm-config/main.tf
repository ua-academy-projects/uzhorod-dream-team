# Instances: profiles expanded, cloud words translated, addresses from ip_index.
locals {
  configuration = var.configuration

  # Expand VM profiles: profile fields first, instance fields override.
  # role is the VM's one identity: its network group (firewall flows, security
  # groups) and its GCP tags. It defaults to the profile name, else the resource key.
  # K3s nodes come from the kubernetes block (kubernetes.tf); a hand-written instance of the same name wins.
  declared_instances = { for key, vm in merge(local.k3s_instances, local.configuration.instances) : key => merge(
    try(local.configuration.profiles[vm.profile], {}),
    { for field, value in vm : field => value if field != "profile" },
    { role = coalesce(try(vm.role, null), try(local.configuration.profiles[vm.profile].role, null), try(vm.profile, null), try(vm.resource_key, null), key) }
  ) }

  placements = {
    for key, vm in local.declared_instances : key => merge(vm, {
      cloud        = coalesce(try(vm.cloud, null), local.configuration.defaults.cloud)
      resource_key = coalesce(try(vm.resource_key, null), key)
    })
  }

  # Cloud-neutral words (size, os, disk type) -> each cloud's own values, from
  # clouds.<cloud>.compute.{sizes,images,disk_types}. ip_index -> a host in the VM's subnet.
  choices = { for key, vm in local.placements : key => {
    compute  = try(local.configuration.clouds[vm.cloud].compute, {})
    size     = coalesce(try(vm.size, null), try(local.configuration.clouds[vm.cloud].compute.defaults.size, null), "INVALID")
    os       = coalesce(try(vm.os, null), try(local.configuration.clouds[vm.cloud].compute.defaults.os, null), "INVALID")
    ip_index = try(vm.ip_index, null)
    subnet_cidr = vm.cloud == "gcp" ? try(local.configuration.clouds.gcp.network.subnet.cidr, null) : vm.cloud == "azure" ? try(local.configuration.clouds.azure.network.vm_subnet, null) : try(
      merge(local.configuration.clouds.aws.network.public_subnets, local.configuration.clouds.aws.network.private_subnets)[
        try(vm.subnet, local.configuration.clouds.aws.compute.defaults.subnet)
      ].cidr,
    null)
    boot_disk = merge(
      { size_gb = 15, type = "standard" },
      try(local.configuration.clouds[vm.cloud].compute.defaults.boot_disk, {}),
      try(vm.boot_disk, {})
    )
  } }

  instances = { for key, vm in local.placements : key => merge(
    try(local.configuration.clouds[vm.cloud].compute.defaults, {}), vm, {
      size         = local.choices[key].size
      os           = local.choices[key].os
      machine_type = try(local.choices[key].compute.sizes[local.choices[key].size], "INVALID")
      # GCP takes an image path; AWS keeps the key of clouds.aws.compute.images (an AMI filter).
      image = vm.cloud == "gcp" ? try(tostring(local.choices[key].compute.images[local.choices[key].os]), "INVALID") : (
        contains(keys(try(local.choices[key].compute.images, {})), local.choices[key].os) ? local.choices[key].os : "INVALID"
      )
      network_ip = local.choices[key].ip_index == null ? null : try(cidrhost(local.choices[key].subnet_cidr, local.choices[key].ip_index), "INVALID")
      region     = coalesce(try(vm.region, null), try(local.configuration.clouds[vm.cloud].region, null), "INVALID")
      # Azure zones are optional: no zone means a regional VM.
      zone = vm.cloud == "azure" ? try(coalesce(try(vm.zone, null), try(local.configuration.clouds.azure.zone, null)), null) : coalesce(try(vm.zone, null), try(local.configuration.clouds[vm.cloud].zone, null), try(
        merge(local.configuration.clouds[vm.cloud].network.public_subnets, local.configuration.clouds[vm.cloud].network.private_subnets)[try(vm.subnet, local.configuration.clouds[vm.cloud].compute.defaults.subnet)].zone,
      null), "INVALID")
      boot_disk = merge(local.choices[key].boot_disk, {
        type = try(local.choices[key].compute.disk_types[local.choices[key].boot_disk.type], "INVALID")
      })
      data_disks = { for name, disk in try(vm.data_disks, {}) : name => merge({ size_gb = 20 }, disk, {
        type = try(local.choices[key].compute.disk_types[try(disk.type, "standard")], "INVALID")
      }) }
    }
  ) }
  gcp                       = local.configuration.clouds.gcp
  aws                       = local.configuration.clouds.aws
  services                  = keys(local.configuration.services)
  gcp_application_resources = try(local.gcp.application_resources, false)

  # Per-service secret and identity names, shared by Terraform and Ansible.
  # GCP patterns can be overridden with clouds.gcp.secret_manager.service_naming.
  gcp_service_naming = merge(
    { secret_id = "datamonitor-%s-env", account_id = "datamonitor-%s", display_name = "Data Monitor %s VM" },
    try(local.gcp.secret_manager.service_naming, {})
  )
  service_names = {
    gcp = { for name in local.services : name => {
      secret_id    = format(local.gcp_service_naming.secret_id, name)
      account_id   = format(local.gcp_service_naming.account_id, name)
      display_name = format(local.gcp_service_naming.display_name, name)
    } }
    aws = { for name in local.services : name => { secret_id = "${try(local.aws.name, "datamonitor")}/${name}/env" } }
  }

  active_vm_clouds   = toset([for vm in values(local.placements) : vm.cloud if vm.resource_key != "bastion"])
  intercloud_enabled = try(local.configuration.intercloud.enabled, false) && length(local.active_vm_clouds) > 1
  # A cloud gets a bastion when it holds VMs or the managed cluster (its API is private).
  bastion_clouds = setunion(local.active_vm_clouds, local.managed_cluster == null ? toset([]) : toset([local.managed_cluster.cloud]))

  # K3s nodes on GCP share one dedicated service account (kubernetes.k3s.node_account_id).
  k3s_node_keys = toset([
    for key, vm in local.instances : vm.resource_key
    if vm.cloud == "gcp" && contains(keys(local.k3s_instances), key)
  ])
  k3s_node_identity = length(local.k3s_node_keys) > 0 && local.gcp_application_resources
  # The nodes share one identity: it gets every permission and secret any node declares.
  k3s_node_access = {
    permissions = toset(flatten([for vm in values(local.instances) : try(vm.permissions, []) if contains(local.k3s_node_keys, vm.resource_key)]))
    secrets     = toset(flatten([for vm in values(local.instances) : try(vm.secrets, []) if contains(local.k3s_node_keys, vm.resource_key)]))
  }
  k3s_node_identity_config = local.k3s == null ? null : {
    account_id      = local.k3s.node_account_id
    token_secret_id = try(local.k3s.token_secret_id, "datamonitor-k3s-token")
  }
}
