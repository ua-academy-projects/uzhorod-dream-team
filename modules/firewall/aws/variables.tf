variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "bastion_cidrs" {
  type = list(string)
}

variable "bastion_ports" {
  type = list(string)
}

variable "tailscale_port" {
  type = number
}

variable "cluster_tcp_ports" {
  type = list(string)
}

variable "cluster_udp_ports" {
  type = list(string)
}

variable "lb_ports" {
  type = list(string)
}

variable "health_check_ports" {
  type = list(string)
}

variable "ingress_tag" {
  type = string
}

variable "ingress_ports" {
  type = list(string)
}

variable "ingress_source_ranges" {
  type = list(string)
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
