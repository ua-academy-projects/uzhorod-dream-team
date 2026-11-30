variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "region" {
  description = "The GCP region, e.g. europe-central2 (modules/network turns config.json's word into it)"
  type        = string
}

variable "subnet_cidr" {
  description = "The VMs' subnet in GCP (clouds.gcp.network.subnet_cidr)"
  type        = string
}
