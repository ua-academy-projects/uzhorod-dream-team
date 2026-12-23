module "layout" {
  source = "./modules/layout"

  config = local.cfg
}

module "network" {
  source = "./modules/network"

  config        = local.cfg
  clouds_used   = module.layout.clouds_used
  nat_clouds    = module.layout.nat_clouds
  locations     = module.layout.locations
  vm_specs      = module.layout.vm_specs
  bastion_specs = module.layout.bastion_specs
  kubernetes    = module.layout.kubernetes
}

module "firewall" {
  source = "./modules/firewall"

  config          = local.cfg
  clouds_used     = module.layout.clouds_used
  network         = module.network
  bastion_specs   = module.layout.bastion_specs
  subnets         = module.layout.subnets
  peer_node_cidrs = module.layout.peer_node_cidrs
  psa_cidr        = local.psa ? local.cfg.clouds.gcp.psa_cidr : null
  kubernetes      = module.layout.kubernetes
}

module "iam" {
  source = "./modules/iam"

  config      = local.cfg
  node_keys   = local.node_keys
  gcp_bastion = contains(keys(module.layout.bastion_specs), "gcp")
  gke_nodes   = local.k8s_cloud == "gcp"
}

module "identity" {
  source = "./modules/identity"

  config        = local.cfg
  clouds_used   = module.layout.clouds_used
  network       = module.network
  vm_specs      = module.layout.vm_specs
  bastion_specs = module.layout.bastion_specs
}

module "registry_access" {
  source = "./modules/registry_access"

  config           = local.cfg
  vm_specs         = module.layout.vm_specs
  identity         = module.identity.ids
  service_accounts = module.iam.emails
}

module "bastion" {
  source = "./modules/bastion"

  config             = local.cfg
  bastion_specs      = module.layout.bastion_specs
  locations          = module.layout.locations
  user_data          = module.cloud_init.bastion_user_data
  network            = module.network
  routed_cidrs       = module.layout.routed_cidrs
  identity           = module.identity.bastion
  service_account    = module.iam.bastion_email
  security_group_ids = try(module.firewall.aws.security_group_ids.bastion, [])
  psa                = local.psa
  admin_user         = module.cloud_init.admin_user
  ssh_public_key     = module.cloud_init.ssh_public_key
}

module "cloud_init" {
  source = "./modules/cloud-init"

  config          = local.cfg
  vm_specs        = module.layout.vm_specs
  bastion_specs   = module.layout.bastion_specs
  routes          = module.layout.routes
  locations       = module.layout.locations
  azure_vault     = module.identity.azure_vault
  azure_client_id = try(module.identity.bastion.azure.client_id, null)
  registry_auth   = module.registry_access.registry_auth
}

module "vm" {
  source = "./modules/vm"

  config             = local.cfg
  vm_specs           = module.layout.vm_specs
  locations          = module.layout.locations
  user_data          = module.cloud_init.user_data
  network            = module.network
  identity           = module.identity.ids
  service_accounts   = module.iam.emails
  security_group_ids = try(module.firewall.aws.security_group_ids, {})
  admin_user         = module.cloud_init.admin_user
  ssh_public_key     = module.cloud_init.ssh_public_key

  depends_on = [module.network]
}

module "workload_identity" {
  source = "./modules/workload_identity"

  config        = local.gcp_cfg
  registry_pull = contains(["azure", "aws"], local.k8s_cloud)
  cluster_oidc  = local.k8s_cloud != ""
  issuer        = try(module.kubernetes.cluster.oidc_issuer, null)
}

module "cloudsql" {
  source = "./modules/cloudsql"
  count  = local.psa && local.gcp ? 1 : 0

  config     = local.gcp_cfg
  network_id = module.network.gcp.network_id
  iam_users  = module.workload_identity.db_user_names

  depends_on = [module.network]
}

module "public_lb" {
  source = "./modules/public_lb"
  count  = try(local.cfg.public.enabled, false) ? 1 : 0

  config     = local.gcp_cfg
  network_id = module.network.gcp.network_id
  instances  = { for k, v in module.vm.vms : k => v.self_link if v.cloud == "gcp" && contains(module.layout.agent_keys, k) }
}

module "registry" {
  source = "./modules/registry"

  config = local.gcp_cfg
  readers = merge(
    { for k in local.node_keys : k => "serviceAccount:${module.iam.emails[k]}" },
    local.k8s_cloud == "gcp" ? { gke-nodes = "serviceAccount:${module.iam.gke_node_email}" } : {},
    contains(["azure", "aws"], local.k8s_cloud) ? { registry = "serviceAccount:${module.workload_identity.registry_email}" } : {},
  )
}

module "monitoring" {
  source = "./modules/monitoring"

  config        = local.gcp_cfg
  vm_monitoring = local.cfg.monitoring.ops_agent && local.gcp
  cluster = local.cfg.monitoring.cluster && module.kubernetes.cluster != null ? {
    cloud               = module.kubernetes.cluster.cloud
    name                = module.kubernetes.cluster.name
    id                  = try(module.kubernetes.aks[0].id, null)
    workspace_id        = try(module.kubernetes.aks[0].workspace_id, null)
    resource_group_name = try(module.network.azure.resource_group_name, null)
    location            = try(module.network.azure.location, null)
    region              = module.layout.locations.aws.region
    log_group_name      = try(module.kubernetes.eks[0].log_group_name, null)
  } : null

  depends_on = [module.vm, module.bastion, module.kubernetes]
}

module "kubernetes" {
  source = "./modules/kubernetes"

  config         = local.gcp_cfg
  kubernetes     = module.layout.kubernetes
  locations      = module.layout.locations
  network        = module.network
  subnets        = module.layout.subnets
  gke_node_email = module.iam.gke_node_email
  monitoring     = local.cfg.monitoring.cluster

  eks_security_group_ids = try(module.firewall.aws.security_group_ids["eks-api"], [])

  depends_on = [module.bastion]
}
