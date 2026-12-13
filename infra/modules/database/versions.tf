terraform {
  required_version = ">= 1.9"

  required_providers {
    google  = { source = "hashicorp/google" }
    aws     = { source = "hashicorp/aws" }
    azurerm = { source = "hashicorp/azurerm" }
    random  = { source = "hashicorp/random" }
  }
}
