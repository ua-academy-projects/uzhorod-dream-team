module "network" {
  source                = "../../modules/network"
  config                = jsondecode(file("${path.module}/../../config.json"))
  aws_account_id        = var.aws_account_id
  azure_subscription_id = var.azure_subscription_id
}

module "firewall" {
  source            = "../../modules/firewall"
  config            = jsondecode(file("${path.module}/../../config.json"))
  networks          = module.network.by_cloud
  ssh_allowed_cidrs = ["${var.my_ip}/32"]
}

module "secrets" {
  source   = "../../modules/secrets"
  config   = jsondecode(file("${path.module}/../../config.json"))
  networks = module.network.by_cloud
}

module "vm" {
  source   = "../../modules/vm"
  config   = jsondecode(file("${path.module}/../../config.json"))
  networks = module.network.by_cloud
  firewall = module.firewall.by_cloud
  secrets  = module.secrets.by_cloud

  depends_on = [module.network, module.firewall]
}

module "kubernetes" {
  source   = "../../modules/kubernetes"
  config   = jsondecode(file("${path.module}/../../config.json"))
  networks = module.network.by_cloud
  firewall = module.firewall.by_cloud
  secrets  = module.secrets.by_cloud

  depends_on = [module.vm]
}

module "database" {
  source   = "../../modules/database"
  config   = jsondecode(file("${path.module}/../../config.json"))
  networks = module.network.by_cloud
  firewall = module.firewall.by_cloud
  password = module.secrets.db_password
}

module "monitoring" {
  source = "../../modules/monitoring"
  config = jsondecode(file("${path.module}/../../config.json"))

  azure = {
    resource_group = try(module.network.by_cloud.azure.resource_group, null)
    location       = try(module.network.by_cloud.azure.location, null)
    vms            = module.vm.azure
    cluster_id     = try(module.kubernetes.by_cloud.azure.id, null)
    workspace_id   = try(module.kubernetes.by_cloud.azure.workspace_id, null)
    database_id    = module.database.azure_id
  }

  depends_on = [module.kubernetes]
}

module "load_balancer" {
  source    = "../../modules/load_balancer"
  config    = jsondecode(file("${path.module}/../../config.json"))
  networks  = module.network.by_cloud
  instances = module.vm.instances
}
