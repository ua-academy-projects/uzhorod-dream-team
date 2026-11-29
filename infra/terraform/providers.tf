terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.9.0"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.73.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.28.1"
    }
    tailscale = {
      source  = "tailscale/tailscale"
      version = "~> 0.30.0"
    }
  }
}

provider "google" {
  project = try(local.cfg.gcp.project_id, null)
  region  = try(local.cfg.mappings.gcp.regions[local.cfg.region].name, null)
  zone    = try(local.cfg.mappings.gcp.regions[local.cfg.region].zones[local.cfg.zone], null)
}

locals {
  used_providers = concat(
    [local.cfg.provider],
    local.cfg.modes.managed_sql ? [try(local.cfg.managed_sql.provider, local.cfg.provider)] : [],
    [for vm in values(local.cfg.vm.instances) : lookup(vm, "provider", local.cfg.provider)],
  )
  aws_used = contains(local.used_providers, "aws")
}

provider "aws" {
  region              = try(local.cfg.mappings.aws.regions[local.cfg.region].name, null)
  allowed_account_ids = local.aws_used ? [local.cfg.aws.account_id] : null

  access_key                  = local.aws_used ? null : "unused"
  secret_key                  = local.aws_used ? null : "unused"
  skip_credentials_validation = !local.aws_used
  skip_requesting_account_id  = !local.aws_used

  default_tags {
    tags = {
      project = local.cfg.name_prefix
    }
  }
}

variable "cloudflare_api_token" {
  type      = string
  sensitive = true
  ephemeral = true
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

provider "tailscale" {
  scopes = ["auth_keys", "policy_file"]
}
