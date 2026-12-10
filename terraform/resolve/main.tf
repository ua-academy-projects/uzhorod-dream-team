# Offline resolver: no providers, no cloud credentials, local state under .deploy/.
# `make resolve` applies it and writes .deploy/resolved.json for the Ansible config role,
# so Terraform and Ansible see exactly the same VM names, zones, tags and disks.
terraform {
  required_version = ">= 1.9"
  backend "local" {
    path = "../../.deploy/resolve.tfstate"
  }
}

variable "config_file" {
  description = "Path to config.json, absolute or relative to terraform/resolve."
  type        = string
  default     = "../../config/config.json"
}

module "vm_config" {
  source        = "../modules/vm-config"
  configuration = jsondecode(file(startswith(var.config_file, "/") ? var.config_file : "${path.root}/${var.config_file}"))
}

output "ansible" {
  description = "Resolved VMs for Ansible."
  value       = module.vm_config.ansible
}
