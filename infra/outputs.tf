output "bastion_public_ip" {
  value = try(module.vm[local.bastion].external_ip, null)
}

output "internal_ips" {
  value = module.network.ips
}

output "k3s_servers" {
  value = { for k in module.layout.server_keys : k => module.network.ips[k] }
}

output "k3s_agents" {
  value = { for k in module.layout.agent_keys : k => module.network.ips[k] }
}

output "k3s_api_ip" {
  value = module.api_lb.ip
}

output "public_ip" {
  value = one(module.public_lb[*].ip)
}

output "registry_url" {
  value = module.registry.url
}

output "wif_provider" {
  value = module.workload_identity.provider_name
}

output "cloudsql_connection_name" {
  value = one(module.cloudsql[*].connection_name)
}

output "monitoring_dashboard_url" {
  value = one(module.monitoring[*].dashboard_url)
}

output "ssh_config" {
  value = "${join("\n\n", [for k, m in module.vm : join("\n", compact([
    "Host gcp-${m.name}",
    "  HostName ${k == local.bastion ? coalesce(m.external_ip, "") : module.network.ips[k]}",
    k == local.bastion ? "  Port ${module.cloud_init.ssh_port}" : "",
    "  User ${k == local.bastion ? "jump" : module.cloud_init.admin_user}",
    "  IdentityFile ${module.cloud_init.ssh_identity_file}",
    "  IdentitiesOnly yes",
    "  UserKnownHostsFile ~/.ssh/iss_gcp/${local.cfg.project.name_prefix}_known_hosts",
    "  StrictHostKeyChecking accept-new",
    "  LogLevel ERROR",
    k == local.bastion ? "" : "  ProxyJump gcp-${try(module.vm[local.bastion].name, "")}",
  ]))])}\n"
}

output "iap_ssh" {
  value = "gcloud compute ssh <vm> --project ${local.cfg.project.id} --zone ${local.cfg.project.zone} --tunnel-through-iap (bastion: add --ssh-flag=-p${module.cloud_init.ssh_port})"
}
