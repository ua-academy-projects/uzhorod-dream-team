variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "zone" {
  description = "The cluster is zonal (GKE's free tier covers one zonal cluster)"
  type        = string
}

variable "network" {
  description = "clouds.gcp.network: subnet_cidr (who may reach the API: the VMs, and you through the bastion's Tailscale), pods_cidr, services_cidr"
  type = object({
    subnet_cidr   = string
    pods_cidr     = string
    services_cidr = string
  })
}

variable "network_id" {
  type = string
}

variable "subnet_id" {
  description = "The nodes, and the API's private address, are in this subnet"
  type        = string
}

variable "nodes" {
  description = "worker => its node pool of one node: { size, disk_type, disk_gb, roles, secrets }"
  type = map(object({
    size      = string
    disk_type = string
    disk_gb   = number
    roles     = list(string)
    secrets   = list(string)
  }))
}

variable "secret_ids" {
  description = "secret => its id (modules/secrets): a node reads its worker's secrets"
  type        = map(string)
}

variable "firewall" {
  description = "The VMs' network tags (modules/firewall): the nodes get them too"
  type        = list(string)
}
