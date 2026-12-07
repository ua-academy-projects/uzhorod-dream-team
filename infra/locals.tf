locals {
  cfg     = jsondecode(file(startswith(var.config_file, "/") ? var.config_file : "${path.module}/${var.config_file}"))
  bastion = module.layout.bastion_key
}
