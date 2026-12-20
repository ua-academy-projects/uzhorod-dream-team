variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "subnet_ids" {
  description = "Subnets the network security group is attached to"
  type        = map(string)
}

variable "bastion_cidrs" {
  type = list(string)
}

variable "bastion_ports" {
  type = list(string)
}

variable "tailscale_port" {
  description = "UDP port of Tailscale on the bastion (direct connections instead of DERP relays)"
  type        = number
}

variable "cluster_tcp_ports" {
  type = list(string)
}

variable "cluster_udp_ports" {
  type = list(string)
}

variable "health_check_ports" {
  description = "Health check ports of the load balancers"
  type        = list(string)
}

variable "ingress_tag" {
  description = "Tag of the nodes behind the external load balancer"
  type        = string
}

variable "ingress_ports" {
  description = "Ports of the external load balancer"
  type        = list(string)
}

variable "ingress_source_ranges" {
  description = "Who may reach the external load balancer ports"
  type        = list(string)
}

variable "node_tag" {
  type = string
}

variable "bastion_tag" {
  type = string
}

variable "forward_cidrs" {
  description = "A database in another cloud: the nodes may send these (database_port) to the bastion; empty: none"
  type        = list(string)
  default     = []
}

variable "database_port" {
  type    = number
  default = 5432
}

variable "database_cidrs" {
  description = "The private endpoint of the database in this VNet; empty: none"
  type        = list(string)
  default     = []
}

variable "database_clients" {
  description = "Tags whose application security groups may reach database_cidrs (the bastion, and the nodes unless the cluster is in another cloud)"
  type        = list(string)
  default     = []
}

variable "managed" {
  description = "The managed cluster (AKS) is in this network: the rules of AKS instead of those of k3s"
  type        = bool
}

variable "private_cidr" {
  description = "The private subnet: the nodes of AKS and the private endpoint of its API"
  type        = string
}

variable "pod_cidr" {
  description = "Range of the pods of AKS (with managed)"
  type        = string
  default     = null
}

variable "ingress_address" {
  description = "Public address of the ingress of AKS (with managed)"
  type        = string
  default     = null
}
