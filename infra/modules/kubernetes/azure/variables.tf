variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "zone" {
  description = "The nodes' availability zone (AKS' control plane is Azure's)"
  type        = string
}

variable "network" {
  description = "clouds.azure.network: pods_cidr (Azure CNI Overlay: the pods' own addresses, not in the VNet) and services_cidr"
  type = object({
    pods_cidr     = string
    services_cidr = string
  })
}

variable "subnet_id" {
  description = "The nodes and the API's private address are in the VMs' subnet; its route table sends the internet to the bastion (outbound_type userDefinedRouting)"
  type        = string
}

variable "resource_group" {
  type = string
}

variable "location" {
  type = string
}

variable "nodes" {
  description = "worker => its node pool of one node: { size, disk_gb, roles, secrets }; the first (by name) is AKS' system pool. All the nodes share one identity, with every worker's roles and secrets"
  type = map(object({
    size    = string
    disk_gb = number
    roles   = list(string)
    secrets = list(string)
  }))
}

variable "secret_ids" {
  description = "secret => its Key Vault id (modules/secrets)"
  type        = map(string)
}
