# Internet egress of the private subnets: Cloud NAT (GCP), NAT Gateway (AWS)
module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name       = var.name
  region     = var.gcp_region
  network    = var.networks.gcp != null ? var.networks.gcp.subnet_networks["private"] : null
  subnet_ids = var.networks.gcp != null ? [var.networks.gcp.subnet_ids["private"]] : []
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds, "aws") ? 1 : 0

  name                = var.name
  vpc_id              = var.networks.aws != null ? var.networks.aws.id : null
  internet_gateway_id = var.networks.aws != null ? var.networks.aws.internet_gateway_id : null
  public_subnet_ids   = var.networks.aws != null ? var.networks.aws.subnet_ids["public"] : {}
  private_subnet_ids  = var.networks.aws != null ? var.networks.aws.subnet_ids["private"] : {}
}
