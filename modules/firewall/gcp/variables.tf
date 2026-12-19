variable "name" {
  type = string
}

variable "managed" {
  description = "A managed cluster: GKE creates the rules of its nodes and load balancers itself, those for k3s are left out"
  type        = bool
  default     = false
}

variable "network_name" {
  type = string
}

variable "bastion_cidrs" {
  type = list(string)
}

variable "bastion_ports" {
  type = list(string)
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
  description = "Network tag of the nodes behind the external load balancer"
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


variable "tailscale_port" {
  description = "UDP port of Tailscale on the bastion (direct connections instead of DERP relays)"
  type        = number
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
