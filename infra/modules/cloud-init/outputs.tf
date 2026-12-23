output "user_data" {
  value = { for k, c in local.vm_cloud_config : k => "#cloud-config\n${yamlencode(c)}" }
}

output "bastion_user_data" {
  value = { for c, d in local.bastion_cloud_config : c => "#cloud-config\n${yamlencode(d)}" }
}

output "admin_user" {
  value = local.admin_user
}

output "ssh_port" {
  value = var.config.access.ssh_port
}

output "ssh_identity_file" {
  value = trimsuffix(var.config.access.ssh_public_key, ".pub")
}

output "ssh_public_key" {
  value = local.ssh_public_key
}
