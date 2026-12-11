terraform {
  required_version = ">= 1.11"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0, < 8.0"
    }

    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0, < 7.0"
    }

    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.34, < 5.0"
    }

    random = {
      source  = "hashicorp/random"
      version = ">= 3.7, < 4.0"
    }
  }

  #   terraform init -backend-config="bucket=$TF_STATE_BUCKET"
  backend "gcs" {
    prefix = "citybikes/dev"
  }
}

provider "google" {
  project = var.project_id
}

provider "aws" {
  region              = jsondecode(file("${path.module}/../../config.json")).clouds.aws.location.regions[jsondecode(file("${path.module}/../../config.json")).region]
  allowed_account_ids = var.aws_account_id != "" ? [var.aws_account_id] : null

  access_key                  = var.aws_account_id != "" ? null : "aws-not-set-up"
  secret_key                  = var.aws_account_id != "" ? null : "aws-not-set-up"
  skip_credentials_validation = var.aws_account_id == ""
  skip_requesting_account_id  = var.aws_account_id == ""
  skip_metadata_api_check     = var.aws_account_id == ""
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy = true
    }
  }

  subscription_id                 = var.azure_subscription_id != "" ? var.azure_subscription_id : "00000000-0000-0000-0000-000000000000"
  resource_provider_registrations = "none"

  tenant_id     = var.azure_subscription_id != "" ? null : "00000000-0000-0000-0000-000000000000"
  client_id     = var.azure_subscription_id != "" ? null : "00000000-0000-0000-0000-000000000000"
  client_secret = var.azure_subscription_id != "" ? null : "azure-not-set-up"
}
