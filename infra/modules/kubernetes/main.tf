locals {
  managed       = try(var.config.kubernetes.managed, false)
  worker_clouds = distinct([for vm in values(var.config.vms.instances) : coalesce(vm.cloud, var.config.default_cloud) if vm.kubernetes == "worker"])
}

module "gcp" {
  source = "./gcp"
  count  = local.managed && contains(local.worker_clouds, "gcp") ? 1 : 0

  config     = var.config
  zone       = var.config.clouds.gcp.location.zones[var.config.zone]
  network    = var.config.clouds.gcp.network
  network_id = var.networks.gcp.network_id
  subnet_id  = var.networks.gcp.subnet_id
}
