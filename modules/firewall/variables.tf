variable "clouds" {
  type = list(string)
}

variable "name" {
  type = string
}

variable "managed" {
  description = "A managed cluster, in any cloud: GCP and AWS leave out the rules for k3s nodes (GKE and EKS create those of their nodes themselves)"
  type        = bool
  default     = false
}

variable "managed_cloud" {
  description = "The cloud of the managed cluster, null for k3s. Azure: one NSG is on both subnets and ends with a deny, so AKS needs rules of its own there instead of those of k3s. AWS: the security group of the API of EKS"
  type        = string
  default     = null
}

variable "pod_cidr" {
  description = "Azure: range of the pods of AKS"
  type        = string
  default     = null
}

variable "networks" {
  description = "Output networks of the network module"
  type        = any
}

variable "bastion_cidrs" {
  description = "Who may ssh to the bastion"
  type        = list(string)
}

variable "bastion_ports" {
  description = "Ports of the nodes the bastion may reach (also what the tailnet reaches through it)"
  type        = list(string)
}

variable "tailscale_port" {
  description = "UDP port of Tailscale on the bastion"
  type        = number
  default     = 41641
}

variable "cluster_tcp_ports" {
  type = list(string)
}

variable "cluster_udp_ports" {
  type = list(string)
}

variable "lb_ports" {
  description = "Ports of the internal load balancer; AWS: open to the VPC (the balancer is the source, not the client)"
  type        = list(string)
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

variable "database" {
  description = <<-EOT
    The managed database: in its `cloud`, the tags `clients` may reach `cidrs`:`port` (Azure; AWS: the security group of the
    database module, GCP: Cloud SQL has no VPC firewall). `forward`: a database in another cloud, in `forward.cloud` (the
    cluster) the nodes may send `forward.cidrs`:`port` to the bastion.
  EOT
  type = object({
    enabled = bool
    cloud   = string
    cidrs   = list(string)
    port    = number
    clients = list(string)
    forward = optional(object({ cloud = string, cidrs = list(string) }))
  })
}
