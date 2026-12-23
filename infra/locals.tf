locals {
  cfg   = jsondecode(file(startswith(var.config_file, "/") ? var.config_file : "${path.module}/${var.config_file}"))
  psa   = try(local.cfg.app.POSTGRES_BACKEND, "") == "cloudsql"
  aws   = contains(module.layout.clouds_used, "aws")
  azure = contains(module.layout.clouds_used, "azure")
  gcp   = contains(module.layout.clouds_used, "gcp")
  gcp_cfg = merge(local.cfg, {
    project = merge(local.cfg.project, {
      region = module.layout.locations.gcp.region
      zone   = module.layout.locations.gcp.zone
    })
  })
  node_keys = setunion(module.layout.server_keys, module.layout.agent_keys)
  k8s_cloud = try(module.layout.kubernetes.cloud, "")
}
