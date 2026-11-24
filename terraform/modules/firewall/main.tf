module "gcp" {
  source     = "./gcp"
  count      = var.gcp_config == null ? 0 : 1
  config     = var.gcp_config
  network_id = var.gcp_network_id
}

module "aws" {
  source   = "./aws"
  count    = var.aws_config == null ? 0 : 1
  name     = var.aws_config.name
  vpc_id   = var.aws_vpc_id
  services = toset(concat(keys(var.aws_instances), var.aws_config.database.provider == "rds" ? ["database"] : []))
  rules = {
    for key, rule in var.aws_rules : key => rule
    if contains(keys(var.aws_instances), rule.source) && contains(concat(keys(var.aws_instances), var.aws_config.database.provider == "rds" ? ["database"] : []), rule.target)
  }
  web_cidrs = contains(keys(var.aws_instances), "ui") ? toset(var.aws_config.web_cidrs) : toset([])
  web_ports = toset([var.aws_config.ports.http, var.aws_config.ports.https])
}
