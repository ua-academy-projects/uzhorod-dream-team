provider "google" {
  project = local.infrastructure.clouds.gcp.project_id
  region  = local.infrastructure.clouds.gcp.region
  zone    = local.infrastructure.clouds.gcp.zone
}

provider "aws" {
  region = local.infrastructure.clouds.aws.region
  # Terraform refuses to touch any other AWS account than the one in config.json
  # (or the -var expected_account_id override), whatever credentials are active.
  allowed_account_ids = local.aws_account_guard == null ? null : [local.aws_account_guard]
  default_tags { tags = local.infrastructure.clouds.aws.tags }
}
