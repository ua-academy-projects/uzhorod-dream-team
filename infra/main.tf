module "vm_config" {
  source        = "./modules/vm-config"
  configuration = local.configuration
}

module "network" {
  source = "./modules/network"
  # GKE and AKS need room in the network: secondary ranges, a node subnet.
  gcp_config = local.gcp_network_enabled ? merge(local.gcp_config, {
    kubernetes_ranges = local.managed_cloud == "gcp" ? { pods = local.managed_cluster.pod_cidr, services = local.managed_cluster.service_cidr } : null
  }) : null
  aws_config = local.aws_network_enabled ? local.aws_config : null
  azure = local.azure_enabled ? merge(local.azure_config, {
    aks_subnet = local.managed_cloud == "azure" ? local.azure_config.network.aks_subnet : null
  }) : null
}

module "firewall" {
  source         = "./modules/firewall"
  gcp_config     = local.gcp_network_enabled ? local.gcp_config : null
  aws_config     = local.aws_network_enabled ? local.aws_config : null
  gcp_network_id = module.network.gcp_network_id
  aws_vpc_id     = module.network.aws_vpc_id
  aws_instances  = local.aws_instances
  aws_rules      = local.aws_rules
  aws_peer_cidr  = local.intercloud_enabled ? local.infrastructure.clouds.gcp.network.subnet.cidr : null
  gcp_peer_cidrs = local.intercloud_enabled ? [for subnet in values(local.infrastructure.clouds.aws.network.private_subnets) : subnet.cidr] : []
  intercloud_ports = local.intercloud_enabled ? toset([
    for key in local.infrastructure.intercloud.allowed_ports : local.application.ports[key]
  ]) : toset([])
  bastion_enabled = contains(local.active_vm_clouds, "aws")
  azure = local.azure_enabled ? {
    name                = local.azure_config.name
    location            = module.network.azure.location
    resource_group_name = module.network.azure.resource_group_name
    vm_subnet           = local.azure_config.network.vm_subnet
    vm_subnet_id        = module.network.azure.vm_subnet_id
    roles               = module.vm_config.azure_roles
    flows               = module.vm_config.azure_flow_rules
    admin_cidrs         = var.azure_admin_cidrs
    bastion_ssh_port    = module.vm_config.azure_bastion.ssh_port
  } : null
}

module "compute" {
  source                        = "./modules/compute"
  gcp_config                    = local.gcp_network_enabled ? local.gcp_config : null
  aws_config                    = local.aws_config
  gcp_subnet_id                 = module.network.gcp_subnet_id
  gcp_service_accounts          = merge(module.secrets.gcp_service_account_emails, { for key in local.k3s_node_keys : key => module.k3s_node_identity[0].email if local.k3s_node_identity })
  gcp_router_enabled            = local.intercloud_enabled
  aws_instances                 = local.aws_instances
  aws_images                    = local.aws_config.compute.images
  aws_subnet_ids                = module.network.aws_subnet_ids
  aws_security_group_ids        = module.firewall.aws_security_group_ids
  aws_profiles                  = module.access.aws_profiles
  aws_bastion_security_group_id = module.firewall.aws_bastion_security_group_id
  aws_router_enabled            = local.intercloud_enabled
  gcp_peer_cidr                 = local.intercloud_enabled ? local.infrastructure.clouds.gcp.network.subnet.cidr : null
  aws_intercloud_ports          = local.intercloud_enabled ? toset([for key in local.infrastructure.intercloud.allowed_ports : local.application.ports[key]]) : toset([])
  azure = local.azure_enabled ? {
    location                       = module.network.azure.location
    resource_group_name            = module.network.azure.resource_group_name
    subnet_id                      = module.network.azure.vm_subnet_id
    application_security_group_ids = module.firewall.azure_application_security_group_ids
    instances                      = local.azure_instances
    bastion                        = module.vm_config.azure_bastion
    images                         = local.azure_config.compute.images
    admin_user                     = var.azure_admin_user
    ssh_public_key                 = file(pathexpand(var.azure_ssh_public_key_file))
  } : null
  depends_on = [module.firewall, module.network]
}

module "intercloud_routes" {
  count  = local.intercloud_enabled ? 1 : 0
  source = "./modules/intercloud-routes"

  gcp_network_id = module.network.gcp_network_id
  gcp_cidr       = local.infrastructure.clouds.gcp.network.subnet.cidr
  gcp_router_ip  = module.compute.gcp_bastion_private_ip
  aws_route_tables = {
    public  = module.network.aws_route_table_ids["public"]
    private = module.network.aws_route_table_ids["private"]
  }
  aws_router_eni    = module.compute.aws_bastion_network_interface_id
  aws_private_cidrs = [for subnet in values(local.aws_config.network.private_subnets) : subnet.cidr]
}

module "dns" {
  source          = "./modules/dns"
  gcp_config      = try(local.infrastructure.clouds.gcp.dns, null)
  aws_config      = try(local.infrastructure.clouds.aws.dns, null)
  gcp_private_ips = module.compute.gcp_private_ips
  gcp_public_ips  = module.compute.gcp_public_ips
  aws_private_ips = module.compute.aws_private_ips
  aws_public_ips  = module.compute.aws_public_ips
}

# Application resources: one call per concern, each module picks its clouds
# (a cloud's input is null when that cloud does not need the resource).
module "secrets" {
  source = "./modules/secrets"
  gcp    = local.gcp_application_resources ? { config = local.gcp_config } : null
  aws    = length(local.aws_services) > 0 ? { secret_names = { for service in local.aws_services : service => module.vm_config.service_names.aws[service].secret_id } } : null
  azure  = local.azure_placement
}

module "registry" {
  source = "./modules/registry"
  gcp = local.gcp_application_resources ? {
    config                 = local.gcp_config
    service_account_emails = module.secrets.gcp_service_account_emails
    services               = local.image_reader_services
    publishers             = var.image_publishers
  } : null
  aws   = local.aws_application_resources ? { name = local.aws_config.name, services = local.image_services } : null
  azure = local.azure_placement
}

module "database" {
  source = "./modules/database"
  gcp = try(local.infrastructure.clouds.gcp.cloud_sql.managed, false) ? {
    config                 = local.gcp_config
    network_id             = module.network.gcp_network_id
    service_account_emails = module.secrets.gcp_service_account_emails
    client_services        = local.database_client_services
  } : null
  aws = local.aws_config.database.provider == "rds" ? {
    name              = local.aws_config.name
    database_name     = local.aws_config.database.name
    subnet_ids        = [for key in keys(local.aws_config.network.private_subnets) : module.network.aws_subnet_ids[key]]
    security_group_id = module.firewall.aws_security_group_ids["database"]
    size              = try(local.aws_config.database.size, "micro")
    allocated_storage = try(local.aws_config.database.allocated_storage, null)
    port              = local.application.ports.postgres
  } : null
  azure = local.azure_enabled && try(local.azure_config.database.provider, "") == "flexible_server" ? merge(local.azure_placement, {
    vnet_id          = module.network.azure.vnet_id
    vnet_name        = module.network.azure.vnet_name
    region           = try(local.azure_config.database.region, local.azure_config.region)
    cidr             = local.azure_config.database.cidr
    database_name    = local.azure_config.database.name
    size             = try(local.azure_config.database.size, "micro")
    postgres_version = try(local.azure_config.database.version, "18")
    storage_gb       = try(local.azure_config.database.storage_gb, 32)
    zone             = try(local.azure_config.database.zone, null)
    key_vault_id     = module.secrets.azure_vault_id
    key_vault_writer = module.secrets.azure_operator_access_id
  }) : null
}

module "access" {
  source = "./modules/access"
  gcp = contains(local.bastion_clouds, "gcp") ? {
    project_id   = local.gcp_config.project_id
    zone         = local.gcp_config.zone
    bastion_name = module.compute.gcp_bastion_name
    ssh_port     = local.gcp_config.compute.instances.bastion.startup.ssh_port
    members      = var.iap_members
  } : null
  aws = length(local.aws_services) > 0 ? {
    name            = local.aws_config.name
    services        = local.aws_services
    secret_arns     = module.secrets.aws_arns
    repository_arns = { for service, arn in module.registry.aws_arns : service => arn if contains(local.image_reader_services, service) }
  } : null
  azure = local.azure_enabled ? {
    principal_ids  = module.compute.azure_principal_ids
    secret_readers = toset(keys(local.azure_instances))
    image_readers  = toset([for key in keys(local.azure_instances) : key if contains(local.image_reader_services, key)])
    key_vault_id   = module.secrets.azure_vault_id
    registry_id    = module.registry.azure_id
  } : null
}

module "monitoring" {
  source = "./modules/monitoring"
  gcp = local.gcp_application_resources ? {
    config                 = local.gcp_config
    monitoring             = local.monitoring
    instance_ids           = module.compute.gcp_numeric_instance_ids
    service_account_emails = module.secrets.gcp_service_account_emails
    public_ips             = merge(module.compute.aws_public_ips, module.compute.gcp_public_ips)
    uptime_host            = try(local.monitoring.gcp.uptime_host, null)
  } : null
  aws = local.aws_application_resources && local.monitoring.aws.enabled ? {
    name          = local.aws_config.name
    instance_ids  = module.compute.aws_instance_ids
    email         = local.monitoring.aws.email
    cpu_threshold = local.monitoring.aws.cpu_threshold
  } : null
}

# Alerts on the managed cluster, grouped by namespace and container (monitoring.json kubernetes).
module "kubernetes_monitoring" {
  source = "./modules/kubernetes-monitoring"
  count  = local.kubernetes_alerts_enabled ? 1 : 0
  cluster = {
    name = module.kubernetes_cluster.cluster.name
    # The application's namespace and those of the add-ons (Traefik, External Secrets).
    namespaces = distinct(concat([local.managed_cluster.namespace], [for addon in values(try(local.configuration.kubernetes.addons, {})) : addon.namespace]))
  }
  alerts = local.monitoring.kubernetes
  gcp = local.managed_cloud == "gcp" ? {
    project_id            = local.infrastructure.clouds.gcp.project_id
    notification_channels = compact([module.monitoring.gcp_notification_channel])
  } : null
  azure = local.managed_cloud == "azure" ? {
    resource_group_name = module.network.azure.resource_group_name
    location            = module.network.azure.location
    cluster_id          = module.kubernetes_cluster.azure_cluster_id
    workspace_id        = module.kubernetes_cluster.azure_log_analytics_workspace_id
    email               = local.monitoring.notification.email
  } : null
  aws = local.managed_cloud == "aws" ? {
    email = local.monitoring.notification.email
  } : null
}

module "gcp_load_balancers" {
  count  = length(local.gcp_load_balancers) > 0 ? 1 : 0
  source = "./modules/load-balancer"

  project_id     = local.infrastructure.clouds.gcp.project_id
  region         = local.infrastructure.clouds.gcp.region
  network_id     = module.network.gcp_network_id
  subnet_id      = module.network.gcp_subnet_id
  load_balancers = local.gcp_load_balancers
  instances = { for key, vm in module.compute.gcp_instance_links : key => merge(vm, {
    groups = local.gcp_instances[key].groups
    # The configured zone is known at plan time, which keeps the per-zone groups plannable.
    zone = coalesce(try(local.gcp_instances[key].zone, null), vm.zone)
  }) if contains(keys(local.gcp_instances), key) }
}

# The K3s nodes' shared service account and join-token secret (GCP only).
module "k3s_node_identity" {
  count  = local.k3s_node_identity ? 1 : 0
  source = "./modules/k3s-node-identity"

  project_id      = local.infrastructure.clouds.gcp.project_id
  account_id      = local.k3s_node_identity_config.account_id
  token_secret_id = local.k3s_node_identity_config.token_secret_id
  repository      = module.registry.gcp_repository
  permissions     = module.vm_config.k3s_node_access.permissions
  secret_ids = toset([
    for service in module.vm_config.k3s_node_access.secrets : module.secrets.gcp_env_secret_ids[service]
  ])
}

# The managed cluster (kubernetes.engine = managed): GKE, AKS or EKS, in kubernetes.cloud.
module "kubernetes_cluster" {
  source = "./modules/kubernetes-cluster"
  gcp = local.managed_cloud == "gcp" ? {
    cluster     = local.managed_cluster
    project_id  = local.infrastructure.clouds.gcp.project_id
    zone        = local.infrastructure.clouds.gcp.zone
    network_id  = module.network.gcp_network_id
    subnet_id   = module.network.gcp_subnet_id
    subnet_cidr = local.infrastructure.clouds.gcp.network.subnet.cidr
    range_names = module.network.gcp_kubernetes_range_names
    repository  = module.registry.gcp_repository
    secret_ids  = module.secrets.gcp_env_secret_ids
  } : null
  azure = local.managed_cloud == "azure" ? {
    cluster             = local.managed_cluster
    location            = module.network.azure.location
    resource_group_name = module.network.azure.resource_group_name
    subnet_id           = module.network.azure.aks_subnet_id
    registry_id         = module.registry.azure_id
  } : null
  aws = local.managed_cloud == "aws" ? {
    cluster    = local.managed_cluster
    subnet_ids = [for key in keys(local.aws_config.network.private_subnets) : module.network.aws_subnet_ids[key]]
    # The AWS bastion exists only with AWS VMs (compute/aws).
    bastion = { enabled = length(local.aws_instances) > 0, security_group_id = module.firewall.aws_bastion_security_group_id }
  } : null
}
