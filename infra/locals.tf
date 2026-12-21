locals {
  configuration = jsondecode(file(startswith(var.config_file, "/") ? var.config_file : "${path.root}/${var.config_file}"))
  # VM resolution lives in modules/vm-config (also used by terraform/resolve for Ansible).
  infrastructure = merge(local.configuration, { instances = module.vm_config.declared_instances })
  application = {
    # config.json ports plus the cluster's own (kubernetes.k3s.ports).
    ports       = module.vm_config.ports
    application = local.configuration.application
  }
  # One service registry drives registries, secrets, IAM and database clients.
  services                 = local.configuration.services
  image_services           = toset([for name, service in local.services : name if service.image])
  image_reader_services    = toset([for name, service in local.services : name if contains(try(service.permissions, []), "read_images")])
  database_client_services = toset([for name, service in local.services : name if contains(try(service.permissions, []), "connect_database")])
  # Per-service secret and VM account names (modules/vm-config, shared with Ansible).
  gcp_secret_services = module.vm_config.service_names.gcp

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

  instances                = module.vm_config.instances
  k3s_node_identity_config = module.vm_config.k3s_node_identity_config
  managed_cluster          = module.vm_config.managed_cluster
  managed_cloud            = try(local.managed_cluster.cloud, null)
  kubernetes_alerts_enabled = (local.managed_cluster != null && local.monitoring.enabled
  && try(local.monitoring.kubernetes.enabled, false) && local.monitoring.notification.enabled)
  bastion_clouds        = module.vm_config.bastion_clouds
  k3s_node_keys         = module.vm_config.k3s_node_keys
  k3s_node_identity     = module.vm_config.k3s_node_identity
  active_vm_clouds      = module.vm_config.active_vm_clouds
  intercloud_enabled    = module.vm_config.intercloud_enabled
  gcp_instances         = module.vm_config.gcp_instances
  gcp_bastion           = module.vm_config.gcp_bastion
  gcp_compute_instances = merge(local.gcp_instances, local.gcp_bastion)

  # Internal TCP load balancers, e.g. one stable address in front of the K3s API servers.
  gcp_load_balancers = contains(local.active_vm_clouds, "gcp") ? {
    for name, lb in module.vm_config.gcp_internal_load_balancers : name => {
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
  # Azure is in use with VMs there or the managed cluster there (both get the bastion).
  azure_enabled = local.azure_config != null && contains(local.bastion_clouds, "azure")
  azure_suffix  = local.azure_config == null ? "" : substr(sha1(local.azure_config.subscription_id), 0, 6)
  azure_placement = local.azure_enabled ? {
    name                = local.azure_config.name
    suffix              = local.azure_suffix
    location            = module.network.azure.location
    resource_group_name = module.network.azure.resource_group_name
  } : null

  gcp_application_resources = try(local.infrastructure.clouds.gcp.application_resources, false)
  aws_application_resources = try(local.infrastructure.clouds.aws.application_resources, false)
  gcp_network_enabled       = length(local.gcp_instances) > 0 || local.gcp_application_resources || try(local.infrastructure.clouds.gcp.cloud_sql.managed, false) || try(local.managed_cluster.cloud == "gcp", false)
  aws_network_enabled       = length(local.aws_instances) > 0 || try(local.infrastructure.clouds.aws.database.provider == "rds", false) || try(local.managed_cluster.cloud == "aws", false)

  gcp_config = merge(local.application, local.infrastructure.clouds.gcp, {
    secret_manager = merge({ for key, value in try(local.infrastructure.clouds.gcp.secret_manager, {}) : key => value if key != "service_naming" }, { services = local.gcp_secret_services })
    compute = {
      bastion   = try(local.gcp_bastion.bastion, null)
      instances = local.gcp_compute_instances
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

  # Compute outputs per cloud; root outputs look a VM up by its cloud and resource key.
  vm_outputs = {
    instance_ids      = { gcp = module.compute.gcp_instance_ids, aws = module.compute.aws_instance_ids, azure = module.compute.azure_instance_ids }
    public_ips        = { gcp = module.compute.gcp_public_ips, aws = module.compute.aws_public_ips, azure = module.compute.azure_public_ips }
    private_ips       = { gcp = module.compute.gcp_private_ips, aws = module.compute.aws_private_ips, azure = module.compute.azure_private_ips }
    private_dns_names = { gcp = module.compute.gcp_private_dns_names, aws = module.compute.aws_private_dns_names, azure = {} }
  }
}
