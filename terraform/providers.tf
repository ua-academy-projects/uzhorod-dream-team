provider "google" {
  project = local.infrastructure.clouds.gcp.project_id
  region  = local.infrastructure.clouds.gcp.region
  zone    = local.infrastructure.clouds.gcp.zone
}

provider "aws" {
  region              = local.infrastructure.clouds.aws.region
  allowed_account_ids = var.expected_account_id == null ? null : [var.expected_account_id]
  default_tags { tags = local.infrastructure.clouds.aws.tags }
}
