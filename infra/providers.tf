provider "google" {
  project = local.cfg.project.id
  region  = module.layout.locations.gcp.region
  zone    = module.layout.locations.gcp.zone

  default_labels = {
    app = "${local.cfg.project.name_prefix}-tracker"
  }
}

provider "aws" {
  region                      = module.layout.locations.aws.region
  profile                     = local.aws ? local.cfg.clouds.aws.profile : null
  access_key                  = local.aws ? null : "unused"
  secret_key                  = local.aws ? null : "unused"
  skip_credentials_validation = !local.aws
  skip_requesting_account_id  = !local.aws
  skip_metadata_api_check     = !local.aws
}

provider "azurerm" {
  features {}

  subscription_id                 = try(local.cfg.clouds.azure.subscription_id, null)
  tenant_id                       = try(local.cfg.clouds.azure.tenant_id, null)
  resource_provider_registrations = local.azure ? "core" : "none"
  resource_providers_to_register  = local.azure ? module.layout.azure_resource_providers : []
  use_cli                         = true
}

provider "azuread" {
  tenant_id = try(local.cfg.clouds.azure.tenant_id, null)
  use_cli   = true
}
