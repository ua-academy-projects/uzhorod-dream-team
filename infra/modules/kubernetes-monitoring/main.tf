# Alerts on the managed cluster, one child per cloud. Every alert is grouped by
# namespace and container (or node), never by pod name: pod names change on each
# rollout, so per-pod series would multiply and the alerts would never close.
module "gcp" {
  source  = "./gcp"
  count   = var.gcp == null ? 0 : 1
  cluster = var.cluster
  alerts  = var.alerts
  gcp     = var.gcp
}

module "azure" {
  source  = "./azure"
  count   = var.azure == null ? 0 : 1
  cluster = var.cluster
  alerts  = var.alerts
  azure   = var.azure
}

module "aws" {
  source  = "./aws"
  count   = var.aws == null ? 0 : 1
  cluster = var.cluster
  alerts  = var.alerts
  aws     = var.aws
}
