module "gcp" {
  source = "./gcp"
  count  = contains(var.topology.active_clouds, "gcp") ? 1 : 0

  cfg         = var.cfg
  alert_email = var.alert_email
  identities  = var.identities.gcp
}
