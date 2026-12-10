module "vm_config" {
  source        = "./modules/vm-config"
  configuration = local.configuration
}

module "network" {
  source     = "./modules/network"
  gcp_config = local.gcp_network_enabled ? local.gcp_config : null
  aws_config = local.aws_network_enabled ? local.aws_config : null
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
}

module "compute" {
  source                        = "./modules/compute"
  gcp_config                    = local.gcp_network_enabled ? local.gcp_config : null
  aws_config                    = local.aws_config
  gcp_subnet_id                 = module.network.gcp_subnet_id
  gcp_service_accounts          = merge(try(module.gcp_secrets[0].service_account_emails, {}), { for key in local.k3s_node_keys : key => module.gcp_kubernetes_nodes[0].email if local.k3s_node_identity })
  gcp_router_enabled            = local.intercloud_enabled
  aws_instances                 = local.aws_instances
  aws_images                    = local.aws_config.compute.images
  aws_subnet_ids                = module.network.aws_subnet_ids
  aws_security_group_ids        = module.firewall.aws_security_group_ids
  aws_profiles                  = try(module.aws_iam[0].profiles, {})
  aws_bastion_security_group_id = module.firewall.aws_bastion_security_group_id
  aws_router_enabled            = local.intercloud_enabled
  gcp_peer_cidr                 = local.intercloud_enabled ? local.infrastructure.clouds.gcp.network.subnet.cidr : null
  aws_intercloud_ports          = local.intercloud_enabled ? toset([for key in local.infrastructure.intercloud.allowed_ports : local.application.ports[key]]) : toset([])
  depends_on                    = [module.firewall, module.network]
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


module "gcp_secrets" {
  count  = local.gcp_application_resources ? 1 : 0
  source = "./modules/secrets/gcp"
  config = local.gcp_config
}

module "gcp_registry" {
  count                  = local.gcp_application_resources ? 1 : 0
  source                 = "./modules/registry/gcp"
  config                 = local.gcp_config
  service_account_emails = module.gcp_secrets[0].service_account_emails
  services               = local.image_services
  publishers             = var.image_publishers
}

module "gcp_sql" {
  count                  = try(local.infrastructure.clouds.gcp.cloud_sql.managed, false) ? 1 : 0
  source                 = "./modules/database/gcp"
  config                 = local.gcp_config
  client_services        = local.database_client_services
  network_id             = module.network.gcp_network_id
  service_account_emails = try(module.gcp_secrets[0].service_account_emails, {})
}

module "gcp_iap" {
  count      = contains(local.active_vm_clouds, "gcp") ? 1 : 0
  source     = "./modules/access/gcp"
  config     = local.gcp_config
  members    = var.iap_members
  depends_on = [module.compute]
}

module "gcp_monitoring" {
  count                  = local.gcp_application_resources ? 1 : 0
  source                 = "./modules/monitoring/gcp"
  config                 = local.gcp_config
  monitoring             = local.monitoring
  instance_ids           = module.compute.gcp_numeric_instance_ids
  service_account_emails = module.gcp_secrets[0].service_account_emails
  public_ips             = merge(module.compute.aws_public_ips, module.compute.gcp_public_ips)
  uptime_host            = try(local.monitoring.gcp.uptime_host, null)
}

module "aws_registry" {
  count    = local.aws_application_resources ? 1 : 0
  source   = "./modules/registry/aws"
  name     = local.aws_config.name
  services = local.image_services
}

module "aws_secrets" {
  count    = length(local.aws_services) > 0 ? 1 : 0
  source   = "./modules/secrets/aws"
  name     = local.aws_config.name
  services = local.aws_services
}

module "aws_iam" {
  count           = length(local.aws_services) > 0 ? 1 : 0
  source          = "./modules/access/aws"
  name            = local.aws_config.name
  services        = local.aws_services
  secret_arns     = module.aws_secrets[0].arns
  repository_arns = try(module.aws_registry[0].arns, {})
}

module "aws_database" {
  count             = local.aws_config.database.provider == "rds" ? 1 : 0
  source            = "./modules/database/aws"
  name              = local.aws_config.name
  database_name     = local.aws_config.database.name
  subnet_ids        = [for key in keys(local.aws_config.network.private_subnets) : module.network.aws_subnet_ids[key]]
  security_group_id = module.firewall.aws_security_group_ids["database"]
  instance_class    = try(local.aws_config.database.instance_class, null)
  allocated_storage = try(local.aws_config.database.allocated_storage, null)
  port              = local.application.ports.postgres
}

module "aws_monitoring" {
  count         = local.aws_application_resources && local.monitoring.aws.enabled ? 1 : 0
  source        = "./modules/monitoring/aws"
  name          = local.aws_config.name
  instance_ids  = module.compute.aws_instance_ids
  email         = local.monitoring.aws.email
  cpu_threshold = local.monitoring.aws.cpu_threshold
}

moved {
  from = module.compute.module.gcp[0].google_compute_instance.instances["bastion"]
  to   = module.compute.module.gcp[0].google_compute_instance.bastion[0]
}

module "gcp_load_balancers" {
  count  = length(local.gcp_load_balancers) > 0 ? 1 : 0
  source = "./modules/load-balancer/gcp"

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

module "gcp_kubernetes_nodes" {
  count  = local.k3s_node_identity ? 1 : 0
  source = "./modules/kubernetes-nodes/gcp"

  project_id      = local.infrastructure.clouds.gcp.project_id
  account_id      = local.gcp_kubernetes.node_account_id
  token_secret_id = try(local.gcp_kubernetes.token_secret_id, "datamonitor-k3s-token")
  repository      = module.gcp_registry[0].repository
  secret_ids = toset([
    for service in keys(local.gcp_secret_services) : module.gcp_secrets[0].env_secret_ids[service]
  ])
}
