locals {
  configuration = jsondecode(file(startswith(var.config_file, "/") ? var.config_file : "${path.root}/${var.config_file}"))
  # VM resolution lives in modules/vm-config (also used by terraform/resolve for Ansible).
  infrastructure = merge(local.configuration, { instances = module.vm_config.declared_instances })
  application = {
    ports       = local.configuration.ports
    application = local.configuration.application
  }
  # One service registry drives registries, secrets, IAM and database clients.
  services                 = local.configuration.services
  image_services           = toset([for name, service in local.services : name if service.image])
  image_reader_services    = toset([for name, service in local.services : name if contains(try(service.permissions, []), "read_images")])
  database_client_services = toset([for name, service in local.services : name if contains(try(service.permissions, []), "connect_database")])
  # Per-service secret and VM account names; override with clouds.gcp.secret_manager.service_naming.
  gcp_service_naming = merge(
    { secret_id = "datamonitor-%s-env", account_id = "datamonitor-%s", display_name = "Data Monitor %s VM" },
    try(local.infrastructure.clouds.gcp.secret_manager.service_naming, {})
  )
  gcp_secret_services = { for name in keys(local.services) : name => {
    secret_id    = format(local.gcp_service_naming.secret_id, name)
    account_id   = format(local.gcp_service_naming.account_id, name)
    display_name = format(local.gcp_service_naming.display_name, name)
  } }

  monitoring = jsondecode(file(startswith(var.monitoring_file, "/") ? var.monitoring_file : "${path.root}/${var.monitoring_file}")).monitoring

  # Terraform has no cidrcontains() function. Compare normalized IPv4 ranges
  # numerically so the overlap and bastion-address guards work in plan/apply.
  gcp_subnet_cidr = local.infrastructure.clouds.gcp.network.subnet.cidr
  aws_vpc_cidr    = local.infrastructure.clouds.aws.network.cidr
  gcp_cidr_octets = [for octet in split(".", cidrhost(local.gcp_subnet_cidr, 0)) : tonumber(octet)]
  aws_cidr_octets = [for octet in split(".", cidrhost(local.aws_vpc_cidr, 0)) : tonumber(octet)]
  gcp_cidr_start  = local.gcp_cidr_octets[0] * 16777216 + local.gcp_cidr_octets[1] * 65536 + local.gcp_cidr_octets[2] * 256 + local.gcp_cidr_octets[3]
  aws_cidr_start  = local.aws_cidr_octets[0] * 16777216 + local.aws_cidr_octets[1] * 65536 + local.aws_cidr_octets[2] * 256 + local.aws_cidr_octets[3]
  gcp_cidr_end    = local.gcp_cidr_start + pow(2, 32 - tonumber(split("/", local.gcp_subnet_cidr)[1])) - 1
  aws_cidr_end    = local.aws_cidr_start + pow(2, 32 - tonumber(split("/", local.aws_vpc_cidr)[1])) - 1

  placements            = module.vm_config.placements
  instances             = module.vm_config.instances
  gcp_kubernetes        = try(local.infrastructure.clouds.gcp.kubernetes, null)
  k3s_node_keys         = module.vm_config.k3s_node_keys
  k3s_node_identity     = module.vm_config.k3s_node_identity
  active_vm_clouds      = module.vm_config.active_vm_clouds
  intercloud_enabled    = module.vm_config.intercloud_enabled
  gcp_instances         = module.vm_config.gcp_instances
  gcp_bastion           = module.vm_config.gcp_bastion
  gcp_compute_instances = merge(local.gcp_instances, local.gcp_bastion)

  # Internal TCP load balancers, e.g. one stable address in front of the K3s API servers.
  gcp_load_balancers = contains(local.active_vm_clouds, "gcp") ? {
    for name, lb in try(local.infrastructure.clouds.gcp.internal_load_balancers, {}) : name => {
      address       = module.vm_config.gcp_load_balancer_addresses[name]
      port          = local.application.ports[lb.port_key]
      backend_group = lb.backend_group
      target_tag    = lb.target_tag
    }
  } : {}

  aws_instances = module.vm_config.aws_instances

  # Azure: one VM resource group per deployment; global names get a stable suffix.
  azure_config    = try(local.infrastructure.clouds.azure, null)
  azure_instances = module.vm_config.azure_instances
  azure_enabled   = local.azure_config != null && length(local.azure_instances) > 0
  azure_suffix    = local.azure_config == null ? "" : substr(sha1(local.azure_config.subscription_id), 0, 6)
  azure_placement = local.azure_enabled ? {
    name                = local.azure_config.name
    suffix              = local.azure_suffix
    location            = module.network.azure.location
    resource_group_name = module.network.azure.resource_group_name
  } : null

  # K3s coherence: servers and workers are the VMs in clouds.gcp.kubernetes.node_groups.
  k3s_nodes         = [for vm in values(local.instances) : vm if length(setintersection(toset(try(vm.groups, [])), toset(try(local.gcp_kubernetes.node_groups, [])))) > 0]
  k3s_server_count  = length([for vm in local.k3s_nodes : vm if contains(try(vm.groups, []), "k3s_servers")])
  k3s_server_clouds = distinct([for vm in local.k3s_nodes : vm.cloud])

  gcp_application_resources = try(local.infrastructure.clouds.gcp.application_resources, false)
  aws_application_resources = try(local.infrastructure.clouds.aws.application_resources, false)
  gcp_network_enabled       = length(local.gcp_instances) > 0 || local.gcp_application_resources || try(local.infrastructure.clouds.gcp.cloud_sql.managed, false)
  aws_network_enabled       = length(local.aws_instances) > 0 || try(local.infrastructure.clouds.aws.database.provider == "rds", false)

  gcp_config = merge(local.application, local.infrastructure.clouds.gcp, {
    secret_manager = merge({ for key, value in try(local.infrastructure.clouds.gcp.secret_manager, {}) : key => value if key != "service_naming" }, { services = local.gcp_secret_services })
    compute = {
      filter_unused_postgres = false
      bastion                = try(local.gcp_bastion.bastion, null)
      defaults               = module.vm_config.gcp_compute_defaults
      instances              = local.gcp_compute_instances
    }
    firewall = { rules = module.vm_config.gcp_firewall_rules }
  })
  aws_config = merge(local.application, local.infrastructure.clouds.aws, {
    compute = merge(local.infrastructure.clouds.aws.compute, { bastion = module.vm_config.aws_bastion })
  })
  aws_services = setunion(toset(keys(local.aws_instances)), local.aws_application_resources ? toset(keys(local.services)) : toset([]))

  aws_rules = module.vm_config.aws_rules

  # The only AWS account Terraform may use: -var expected_account_id, else clouds.aws.account_id.
  aws_account_guard = try(coalesce(var.expected_account_id, try(local.infrastructure.clouds.aws.account_id, null)), null)
}
