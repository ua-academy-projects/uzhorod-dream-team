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

provider "azurerm" {
  subscription_id = try(local.infrastructure.clouds.azure.subscription_id, null)
  # Providers this deployment needs are registered once (see README); do not
  # register every provider namespace on the subscription.
  resource_provider_registrations = "none"
  features {
    key_vault {
      # A destroyed vault is purged, so the same name can be created again.
      purge_soft_delete_on_destroy = true
    }
  }
}
