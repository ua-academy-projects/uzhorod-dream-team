module "topology" {
  source = "../topology"

  cfg = var.cfg
}

module "gcp" {
  source = "./gcp"
  count  = contains(module.topology.active_clouds, "gcp") ? 1 : 0

  cfg         = var.cfg
  alert_email = var.alert_email
  identities  = var.identities.gcp
}
