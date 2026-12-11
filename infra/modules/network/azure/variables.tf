variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "network" {
  description = "clouds.azure.network: the VNet and its subnets"
  type = object({
    vnet_cidr       = string
    subnet_cidr     = string
    public_subnet   = string
    database_subnet = string
  })
}

variable "location" {
  description = "The Azure region, e.g. polandcentral (modules/network turns config.json's word into it)"
  type        = string
}

variable "subscription_id" {
  description = "The Azure subscription bootstrap.sh set up (TF_VAR_azure_subscription_id); empty = Azure not set up"
  type        = string
}
