terraform {
  required_version = ">= 1.9, < 2.0"

  # One backend for both clouds. Initialize only after the state migration review.
  backend "gcs" {}

  required_providers {
    google  = { source = "hashicorp/google", version = "6.8.0" }
    aws     = { source = "hashicorp/aws", version = "~> 6.0" }
    azurerm = { source = "hashicorp/azurerm", version = "~> 4.0" }
    random  = { source = "hashicorp/random", version = "~> 3.6" }
  }
}
