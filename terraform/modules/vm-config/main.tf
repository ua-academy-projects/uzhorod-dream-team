locals {
  configuration = var.configuration

  # Expand VM profiles: profile fields first, instance fields override.
  # role is the VM's one identity: its network group (firewall flows, security
  # groups) and its GCP tags. It defaults to the profile name, else the resource key.
  declared_instances = { for key, vm in local.configuration.instances : key => merge(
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

  # Bastions and load balancers use the same vocabulary.
  # Shared bastion shape (top-level bastion) plus each cloud's own settings.
  gcp_bastion_config = try(local.configuration.clouds.gcp.compute.bastion, null) == null ? null : merge(
    try(local.configuration.bastion, {}), local.configuration.clouds.gcp.compute.bastion
  )
  gcp_bastion_resolved = local.gcp_bastion_config == null ? null : {
    machine_type = try(local.configuration.clouds.gcp.compute.sizes[local.gcp_bastion_config.size], "INVALID")
    image        = try(tostring(local.configuration.clouds.gcp.compute.images[coalesce(try(local.gcp_bastion_config.os, null), local.configuration.clouds.gcp.compute.defaults.os)]), "INVALID")
    network_ip   = try(cidrhost(local.configuration.clouds.gcp.network.subnet.cidr, local.gcp_bastion_config.ip_index), "INVALID")
    boot_disk = {
      size_gb = try(local.gcp_bastion_config.boot_disk.size_gb, 10)
      type    = try(local.configuration.clouds.gcp.compute.disk_types[try(local.gcp_bastion_config.boot_disk.type, "standard")], "INVALID")
    }
  }
  aws_bastion_config = try(local.configuration.clouds.aws.compute.bastion, null) == null ? null : merge(
    try(local.configuration.bastion, {}), local.configuration.clouds.aws.compute.bastion
  )
  aws_bastion_resolved = local.aws_bastion_config == null ? null : {
    machine_type     = try(local.configuration.clouds.aws.compute.sizes[local.aws_bastion_config.size], "INVALID")
    image            = contains(keys(try(local.configuration.clouds.aws.compute.images, {})), local.aws_bastion_config.os) ? local.aws_bastion_config.os : "INVALID"
    subnet           = local.aws_bastion_config.subnet
    auth_secret_name = local.aws_bastion_config.auth_secret_name
    boot_disk = {
      size_gb = try(local.aws_bastion_config.boot_disk.size_gb, 10)
      type    = try(local.configuration.clouds.aws.compute.disk_types[try(local.aws_bastion_config.boot_disk.type, "standard")], "INVALID")
    }
  }
  azure_bastion_config = try(local.configuration.clouds.azure.compute.bastion, null) == null ? null : merge(
    try(local.configuration.bastion, {}), local.configuration.clouds.azure.compute.bastion
  )
  azure_bastion_resolved = local.azure_bastion_config == null ? null : {
    machine_type = try(local.configuration.clouds.azure.compute.sizes[local.azure_bastion_config.size], "INVALID")
    image        = contains(keys(try(local.configuration.clouds.azure.compute.images, {})), try(local.azure_bastion_config.os, "")) ? local.azure_bastion_config.os : "INVALID"
    network_ip   = try(cidrhost(local.configuration.clouds.azure.network.vm_subnet, local.azure_bastion_config.ip_index), "INVALID")
    ssh_port     = local.azure_bastion_config.ssh_port
    boot_disk = {
      size_gb = try(local.azure_bastion_config.boot_disk.size_gb, 30)
      type    = try(local.configuration.clouds.azure.compute.disk_types[try(local.azure_bastion_config.boot_disk.type, "standard")], "INVALID")
    }
  }
  gcp_compute_defaults = try({
    machine_type           = try(local.configuration.clouds.gcp.compute.sizes[local.configuration.clouds.gcp.compute.defaults.size], "INVALID")
    public_ip              = local.configuration.clouds.gcp.compute.defaults.public_ip
    attach_service_account = local.configuration.clouds.gcp.compute.defaults.attach_service_account
    boot_disk = {
      image   = try(local.configuration.clouds.gcp.compute.images[local.configuration.clouds.gcp.compute.defaults.os], "INVALID")
      size_gb = local.configuration.clouds.gcp.compute.defaults.boot_disk.size_gb
      type    = try(local.configuration.clouds.gcp.compute.disk_types[local.configuration.clouds.gcp.compute.defaults.boot_disk.type], "INVALID")
    }
  }, null)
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

  gcp                       = local.configuration.clouds.gcp
  aws                       = local.configuration.clouds.aws
  services                  = keys(local.configuration.services)
  gcp_application_resources = try(local.gcp.application_resources, false)

  active_vm_clouds   = toset([for vm in values(local.placements) : vm.cloud if vm.resource_key != "bastion"])
  intercloud_enabled = try(local.configuration.intercloud.enabled, false) && length(local.active_vm_clouds) > 1

  # K3s nodes get one dedicated service account (see clouds.gcp.kubernetes).
  gcp_kubernetes = try(local.gcp.kubernetes, null)
  k3s_node_keys = local.gcp_kubernetes == null ? toset([]) : toset([
    for vm in values(local.instances) : vm.resource_key
    if vm.cloud == "gcp" && length(setintersection(toset(try(vm.groups, [])), toset(local.gcp_kubernetes.node_groups))) > 0
  ])
  k3s_node_identity = length(local.k3s_node_keys) > 0 && local.gcp_application_resources
  # The nodes share one identity: it gets every permission and secret any node declares.
  k3s_node_access = {
    permissions = toset(flatten([for vm in values(local.instances) : try(vm.permissions, []) if contains(local.k3s_node_keys, vm.resource_key)]))
    secrets     = toset(flatten([for vm in values(local.instances) : try(vm.secrets, []) if contains(local.k3s_node_keys, vm.resource_key)]))
  }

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
        ssh_port = try(local.gcp.compute.bastion.ssh_port, 56789)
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
      zone         = local.aws.network.private_subnets[local.aws_bastion_config.subnet].zone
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

  # Cloud-neutral network flows -> GCP firewall rules and AWS security group rules.
  flows = [for flow in try(local.configuration.network_flows, []) : merge(flow, {
    protocol = try(flow.protocol, "tcp")
    requires = try(flow.requires, null)
    clouds   = try(flow.clouds, ["gcp", "aws", "azure"])
  })]
  # "*" = every internal VM: each application VM's group tag plus internal-service.
  gcp_internal_tags = distinct(concat(flatten([for vm in values(local.gcp_instances) : [for group in vm.network_groups : "${group}-service"]]), ["internal-service"]))
  gcp_flow_rules = [for flow in local.flows : {
    name        = "allow-${flow.name}"
    source_tags = [for group in flow.from : "${group}-service"]
    target_tags = flow.to == ["*"] ? local.gcp_internal_tags : [for group in flow.to : "${group}-service"]
    allowed     = [{ protocol = flow.protocol, port_keys = flow.port_keys }]
    requires    = flow.requires
  } if contains(flow.clouds, "gcp")]
  # Edge rules (CIDR sources such as the web or IAP) stay in clouds.gcp.firewall.rules.
  gcp_firewall_rules = concat([for rule in local.gcp.firewall.rules : merge(rule, { requires = null })], local.gcp_flow_rules)

  # AWS keys: <source>_<port key>, or <source>_database for the database flow,
  # with :<target> appended when a flow has several targets.
  aws_database_target = try(local.aws.database.provider, "") == "rds" ? "database" : "postgres"
  aws_flow_rules = { for rule in flatten([
    for flow in local.flows : [
      for pair in setproduct(flow.from, flow.to, flow.port_keys) : {
        key      = "${pair[0]}_${flow.requires == "self_managed_database" ? "database" : pair[2]}${length(flow.to) > 1 ? ":${pair[1]}" : ""}"
        source   = pair[0]
        target   = flow.requires == "self_managed_database" ? local.aws_database_target : pair[1]
        port     = local.configuration.ports[pair[2]]
        protocol = flow.protocol
      }
    ] if contains(flow.clouds, "aws") && !contains(flow.to, "*") && (flow.requires != "hybrid_backend" || local.configuration.application.app_backend == "hybrid")
  ]) : rule.key => { source = rule.source, target = rule.target, port = rule.port, protocol = rule.protocol } }

  # Azure: one application security group per role; "*" targets the whole VM subnet.
  azure_roles = toset(concat([for vm in values(local.azure_instances) : vm.role], local.azure_bastion == null ? [] : ["bastion"]))
  azure_flow_rules = [for flow in local.flows : {
    name     = flow.name
    from     = flow.from
    to       = flow.to
    protocol = flow.protocol
    ports    = [for key in flow.port_keys : local.configuration.ports[key]]
    } if contains(flow.clouds, "azure") && length(setintersection(toset(flow.from), local.azure_roles)) > 0 && (
    contains(flow.to, "*") || length(setintersection(toset(flow.to), local.azure_roles)) > 0
    ) && flow.requires != "self_managed_database" && (flow.requires != "hybrid_backend" || local.configuration.application.app_backend == "hybrid")
  ]

  # Field set the Ansible roles read (compute.instances); the AWS addresses are
  # filled in by Ansible from the live EC2 inventory.
  ansible_gcp_fields = ["name", "machine_type", "region", "zone", "network_ip", "tags", "groups", "public_ip", "static_public_ip", "attach_service_account", "boot_disk", "data_disks", "startup"]
  ansible_aws_fields = ["name", "machine_type", "region", "zone", "network_ip", "groups", "public_ip", "boot_disk", "data_disks", "startup"]
}
