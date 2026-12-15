# Internet egress of the private subnets: Cloud NAT (GCP), NAT Gateway (AWS, Azure); forward.cidrs through the bastion
module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name       = var.name
  region     = var.gcp_region
  network    = var.networks.gcp != null ? var.networks.gcp.subnet_networks["private"] : null
  subnet_ids = var.networks.gcp != null ? [var.networks.gcp.subnet_ids["private"]] : []

  forward_cidrs = var.forward.cloud == "gcp" ? var.forward.cidrs : []
  forward_ip    = var.forward.ip
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds, "aws") ? 1 : 0

  name                = var.name
  vpc_id              = var.networks.aws != null ? var.networks.aws.id : null
  internet_gateway_id = var.networks.aws != null ? var.networks.aws.internet_gateway_id : null
  public_subnet_ids   = var.networks.aws != null ? var.networks.aws.subnet_ids["public"] : {}
  private_subnet_ids  = var.networks.aws != null ? var.networks.aws.subnet_ids["private"] : {}

  forward_cidrs  = var.forward.cloud == "aws" ? var.forward.cidrs : []
  forward_nic_id = var.forward.nic_id
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds, "azure") ? 1 : 0

  name                = var.name
  region              = var.networks.azure != null ? var.networks.azure.region : null
  resource_group_name = var.networks.azure != null ? var.networks.azure.resource_group_name : null
  subnet_ids          = var.networks.azure != null ? { private = var.networks.azure.subnet_ids["private"] } : {}

  forward_cidrs = var.forward.cloud == "azure" ? var.forward.cidrs : []
  forward_ip    = var.forward.ip
}
