# Secrets of the workloads, in the cloud of the cluster: GCP Secret Manager or AWS Secrets Manager, the same names.
# External Secrets in the cluster reads them (manifests/external-secrets). The values come from tofu.
module "gcp" {
  source = "./gcp"
  count  = var.cloud == "gcp" ? 1 : 0

  name       = var.name
  project_id = var.project_id
  region     = var.region
  names      = var.names
  values     = var.values
}

module "aws" {
  source = "./aws"
  count  = var.cloud == "aws" ? 1 : 0

  name   = var.name
  names  = var.names
  values = var.values
}
