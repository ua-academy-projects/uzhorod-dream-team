variable "config" {
  description = "infra/config.json as a whole; this module uses prefix and ssh.bastion_port"
  type = object({
    prefix = string
    ssh    = object({ bastion_port = number })
  })
}

variable "network_id" {
  description = "The VPC (modules/network)"
  type        = string
}

variable "subnet_cidr" {
  description = "The VMs' subnet in GCP (clouds.gcp.network.subnet_cidr)"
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
  description = "Whether the k3s cluster is in GCP (its rules are written only then)"
  type        = bool
}

variable "pods_cidrs" {
  description = "GKE's pods' addresses (when the cluster is GKE): they reach the VMs like the VMs do"
  type        = list(string)
}
