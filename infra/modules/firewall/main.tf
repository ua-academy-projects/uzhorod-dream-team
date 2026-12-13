module "gcp" {
  source     = "./gcp"
  count      = var.gcp_config == null ? 0 : 1
  config     = var.gcp_config
  network_id = var.gcp_network_id
  peer_cidrs = var.gcp_peer_cidrs
  peer_ports = var.intercloud_ports
}

module "aws" {
  source   = "./aws"
  count    = var.aws_config == null ? 0 : 1
  name     = var.aws_config.name
  vpc_id   = var.aws_vpc_id
  vpc_cidr = var.aws_config.network.cidr
  services = setunion(
    toset(flatten([for vm in values(var.aws_instances) : tolist(vm.network_groups)])),
    var.aws_config.database.provider == "rds" ? toset(["database"]) : toset([])
  )
  rules = {
    for key, rule in var.aws_rules : key => rule
    if contains(setunion(
      toset(flatten([for vm in values(var.aws_instances) : tolist(vm.network_groups)])),
      var.aws_config.database.provider == "rds" ? toset(["database"]) : toset([])
      ), rule.source) && contains(setunion(
      toset(flatten([for vm in values(var.aws_instances) : tolist(vm.network_groups)])),
      var.aws_config.database.provider == "rds" ? toset(["database"]) : toset([])
    ), rule.target)
  }
  web_cidrs        = contains(keys(var.aws_instances), "ui") ? toset(var.aws_config.web_cidrs) : toset([])
  web_groups       = contains(keys(var.aws_instances), "ui") ? var.aws_instances["ui"].network_groups : toset([])
  web_ports        = toset([var.aws_config.ports.http, var.aws_config.ports.https])
  peer_cidr        = var.aws_peer_cidr
  intercloud_ports = var.intercloud_ports
  bastion_enabled  = var.bastion_enabled
}

module "azure" {
  source              = "./azure"
  count               = var.azure == null ? 0 : 1
  name                = var.azure.name
  location            = var.azure.location
  resource_group_name = var.azure.resource_group_name
  vm_subnet           = var.azure.vm_subnet
  vm_subnet_id        = var.azure.vm_subnet_id
  roles               = var.azure.roles
  flows               = var.azure.flows
  admin_cidrs         = var.azure.admin_cidrs
  bastion_ssh_port    = var.azure.bastion_ssh_port
}
