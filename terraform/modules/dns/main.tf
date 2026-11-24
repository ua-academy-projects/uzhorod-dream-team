module "gcp" {
  count       = var.gcp_config == null ? 0 : 1
  source      = "./gcp"
  config      = var.gcp_config
  private_ips = var.gcp_private_ips
  public_ips  = var.gcp_public_ips
}

module "aws" {
  count       = var.aws_config == null ? 0 : 1
  source      = "./aws"
  config      = var.aws_config
  private_ips = var.aws_private_ips
  public_ips  = var.aws_public_ips
}

output "gcp_record_names" {
  value = var.gcp_config == null ? {} : module.gcp[0].record_names
}

output "aws_record_names" {
  value = var.aws_config == null ? {} : module.aws[0].record_names
}
