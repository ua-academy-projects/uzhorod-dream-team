terraform {
  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9.1"
    }
    google = {
      source  = "hashicorp/google"
      version = "~> 8.9.0"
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
  region  = try(local.cfg.mappings.gcp.regions[local.cfg.region], null)
  zone    = try(local.cfg.mappings.gcp.zones[local.cfg.zone], null)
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
  scopes = ["policy_file"]
}
