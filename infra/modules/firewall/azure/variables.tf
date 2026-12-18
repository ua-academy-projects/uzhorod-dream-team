variable "config" {
  description = "infra/config.json as a whole; this module uses prefix and ssh.bastion_port"
  type = object({
    prefix = string
    ssh    = object({ bastion_port = number })
  })
}

variable "network" {
  description = "clouds.azure.network: the subnets' ranges"
  type = object({
    subnet_cidr   = string
    public_subnet = string
  })
}

variable "subnets" {
  description = "The subnets the rules go on (modules/network): public = the bastion, private = the VMs"
  type = object({
    public  = string
    private = string
  })
}

variable "resource_group" {
  description = "The resource group (modules/network)"
  type        = string
}

variable "location" {
  description = "The Azure region (modules/network)"
  type        = string
}

variable "peer_cidrs" {
  description = "The subnets of the other clouds in use: their VMs reach ours through the bastions (Tailscale)"
  type        = list(string)
}

variable "internal_ports" {
  description = "The services' ports between the VMs"
  type        = list(string)
}

variable "ssh_allowed_cidrs" {
  description = "Who may SSH to the bastion"
  type        = list(string)
}

variable "k3s" {
  description = "Whether the k3s nodes are in Azure: their ports and the load balancer's health checks"
  type        = bool
}

variable "aks_pods_cidr" {
  description = "AKS's pods' addresses when the cluster is AKS (else null): AKS's nodes and pods talk to each other on any port"
  type        = string
}
