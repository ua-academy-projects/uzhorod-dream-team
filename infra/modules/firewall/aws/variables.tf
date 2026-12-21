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
  description = "The VMs' private subnet in AWS (clouds.aws.network.subnet_cidr)"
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
  description = "The k3s cluster is in AWS: its nodes get one more security group (the API, etcd, kubelet, flannel)"
  type        = bool
}
