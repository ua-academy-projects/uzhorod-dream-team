variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "zones" {
  description = "Zones of providers.aws.zones: known at plan time, unlike the keys of subnet_ids (the preconditions check against them)"
  type        = list(string)
}

variable "subnet_ids" {
  description = "Zone => private subnet, with its NAT gateway in place: the endpoint of the API (all of them, at least two zones) and the nodes (the zones of their pool)"
  type        = map(string)
}

variable "api_security_group_id" {
  description = "Security group of the API (TCP 443 from the bastion), its rule in place"
  type        = string
}

variable "node_security_group_id" {
  description = "Security group of the nodes (the database, the bastion), besides the cluster security group of EKS"
  type        = string
}

variable "roles" {
  description = "Role ARNs, their policies attached: cluster, node, ebs_csi (EBS CSI driver), lbc (AWS Load Balancer Controller)"
  type = object({
    cluster = string
    node    = string
    ebs_csi = string
    lbc     = string
  })
}

variable "ingress" {
  description = "Elastic IP for the NLB of the Service of Traefik: name = allocation id, address"
  type = object({
    name    = string
    address = string
  })
}

variable "service_cidr" {
  type = string
}

variable "maintenance_window" {
  description = "Must be null: EKS has no maintenance window (checked in main.tf)"
  type = object({
    days           = list(string)
    start_utc      = string
    duration_hours = number
  })
}

variable "deletion_protection" {
  type = bool
}

variable "node_pools" {
  description = "Name => spec. null in machine_type, zones or disk_type = a key that is not in providers.aws, in nodes_per_zone = not set (checked in main.tf)"
  type = map(object({
    machine_type   = string
    zones          = list(string)
    nodes_per_zone = number
    disk_size_gb   = number
    disk_type      = string
  }))
}
