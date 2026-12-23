locals {
  ssh_port = module.cloud_init.ssh_port
  hosts = merge(
    { for k, v in module.vm.vms : "${v.cloud}-${local.cfg.project.name_prefix}-${k}" => { cloud = v.cloud, ip = v.internal_ip, port = 22 } },
    { for c, b in module.bastion.bastions : "${c}-${local.cfg.project.name_prefix}-jump" => { cloud = c, ip = b.internal_ip, port = local.ssh_port, public = b.external_ip } },
  )
}

output "checks" {
  value = module.layout.checks
}

output "bastions" {
  value = module.bastion.bastions
}

output "internal_ips" {
  value = { for k, v in module.vm.vms : k => v.internal_ip }
}

output "k3s_servers" {
  value = { for k in module.layout.server_keys : k => module.layout.vm_specs[k].ip }
}

output "k3s_agents" {
  value = { for k in module.layout.agent_keys : k => module.layout.vm_specs[k].ip }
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
  value = module.monitoring.dashboard_url
}

output "ssh_config" {
  value = "${join("\n\n", concat(
    [for h, v in local.hosts : join("\n", [
      "Host ${h}",
      "  HostName ${v.ip}",
      "  Port ${v.port}",
      "  User ${module.cloud_init.admin_user}",
      "  IdentityFile ${module.cloud_init.ssh_identity_file}",
      "  IdentitiesOnly yes",
      "  UserKnownHostsFile ~/.ssh/iss_gcp/${local.cfg.project.name_prefix}_known_hosts",
      "  StrictHostKeyChecking accept-new",
      "  LogLevel ERROR",
    ])],
    [for h, v in local.hosts : join("\n", compact([
      "Host ${h}-via-jump",
      "  HostName ${can(v.public) ? coalesce(v.public, "") : v.ip}",
      "  Port ${v.port}",
      "  User ${module.cloud_init.admin_user}",
      "  IdentityFile ${module.cloud_init.ssh_identity_file}",
      "  IdentitiesOnly yes",
      "  UserKnownHostsFile ~/.ssh/iss_gcp/${local.cfg.project.name_prefix}_known_hosts",
      "  StrictHostKeyChecking accept-new",
      "  LogLevel ERROR",
      can(v.public) ? "" : "  ProxyJump jump@${coalesce(module.bastion.bastions[v.cloud].external_ip, "")}:${local.ssh_port}",
    ])) if try(module.layout.bastion_specs[v.cloud].ssh, false)],
  ))}\n"
}

output "recovery_ssh" {
  value = join(" ", compact([
    local.gcp ? "GCP: gcloud compute ssh <vm> --project ${local.cfg.project.id} --zone ${module.layout.locations.gcp.zone} --tunnel-through-iap (bastion: add --ssh-flag=-p${local.ssh_port})." : "",
    local.azure ? "Azure: az vm run-command invoke --command-id RunShellScript (no IAP, no serial login)." : "",
    local.aws ? "AWS: SSM is not set up and iss-admin has no password: recreate the VM (no IAP)." : "",
  ]))
}

output "kubernetes" {
  value = {
    type               = module.layout.kubernetes.type
    cloud              = try(module.layout.kubernetes.cloud, null)
    name               = try(module.layout.kubernetes.name, null)
    kubeconfig_command = local.k8s_cloud == "gcp" ? "gcloud container clusters get-credentials ${module.layout.kubernetes.name} --zone ${module.layout.locations.gcp.zone} --project ${local.cfg.project.id} --internal-ip" : local.k8s_cloud == "azure" ? "az aks get-credentials -g ${local.cfg.project.name_prefix}-rg -n ${module.layout.kubernetes.name} --admin --file ~/.kube/${module.layout.kubernetes.name}.yaml" : local.k8s_cloud == "aws" ? "aws eks update-kubeconfig --name ${module.layout.kubernetes.name} --region ${module.layout.locations.aws.region} --profile ${local.cfg.clouds.aws.profile} --kubeconfig ~/.kube/${module.layout.kubernetes.name}.yaml" : null
  }
}
