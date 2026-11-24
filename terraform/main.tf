module "vm_config" {
  source        = "./modules/vm-config"
  configuration = local.infrastructure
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
}

module "compute" {
  source                 = "./modules/compute"
  gcp_config             = local.gcp_network_enabled ? local.gcp_config : null
  aws_config             = local.aws_config
  gcp_subnet_id          = module.network.gcp_subnet_id
  gcp_service_accounts   = try(module.gcp_secrets[0].service_account_emails, {})
  aws_instances          = local.aws_instances
  aws_subnet_ids         = module.network.aws_subnet_ids
  aws_security_group_ids = module.firewall.aws_security_group_ids
  aws_profiles           = try(module.aws_iam[0].profiles, {})
  depends_on             = [module.firewall]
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
  publishers             = var.image_publishers
}

module "gcp_sql" {
  count                  = try(local.infrastructure.clouds.gcp.cloud_sql.managed, false) ? 1 : 0
  source                 = "./modules/database/gcp"
  config                 = local.gcp_config
  network_id             = module.network.gcp_network_id
  service_account_emails = try(module.gcp_secrets[0].service_account_emails, {})
}

module "gcp_iap" {
  count      = contains(keys(local.gcp_instances), "bastion") ? 1 : 0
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
  services = toset(["fetcher", "history", "ui"])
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
