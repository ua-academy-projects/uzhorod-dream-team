variable "clouds" {
  description = "The cloud of the managed cluster, empty for k3s"
  type        = list(string)
}

variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "gcp_region" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "networks" {
  description = "Output networks of the network module"
  type        = any
}

variable "authorized_cidrs" {
  description = "GCP: who may reach the private API besides the nodes and the pods, name => CIDR (the bastion of the cloud of the cluster). Azure: a rule of modules/firewall"
  type        = map(string)
}

variable "settings" {
  description = "From config.json kubernetes.managed (null for k3s); maintenance_window null = the cloud decides"
  type = object({
    maintenance_window = object({
      days           = list(string)
      start_utc      = string
      duration_hours = number
    })
    deletion_protection = bool
  })
}

variable "node_pools" {
  description = "Name => spec with provider values (local.node_pools of the root)"
  type = map(object({
    machine_type   = string
    zones          = list(string)
    nodes_per_zone = number
    disk_size_gb   = number
    disk_type      = string
  }))
}

variable "node_tags" {
  description = "GCP: network tags of the nodes"
  type        = list(string)
}

variable "secure_boot" {
  type = bool
}

variable "pod_cidr" {
  description = "Azure: range of the pods (overlay). GCP takes the secondary ranges of the network"
  type        = string
}

variable "service_cidr" {
  description = "Azure, AWS: range of the services"
  type        = string
}

variable "azure" {
  description = "Azure: what the cluster takes from the other modules, each ready to use: the subnet with its NAT gateway, the groups with their rules, the identity with its roles. null in another cloud"
  type = object({
    subnet_id    = string
    node_asg_ids = list(string)
    identity     = object({ id = string, tenant_id = string })
  })
  default = null
}

variable "aws" {
  description = "AWS: the zones of providers.aws.zones, and what the cluster takes from the other modules, each ready to use: the private subnets (zone => id) with their NAT gateway, the security groups of the API (with its rule) and of the nodes, the roles with their policies. null in another cloud"
  type = object({
    zones                  = list(string)
    subnet_ids             = map(string)
    api_security_group_id  = string
    node_security_group_id = string
    roles = object({
      cluster = string
      node    = string
      ebs_csi = string
      lbc     = string
    })
  })
  default = null
}

variable "container_metrics" {
  description = "config.json monitoring.cloud.container_metrics: the paid metrics of the containers in the cloud of the cluster (GKE: kube state and cAdvisor/Kubelet with Managed Service for Prometheus; AKS: managed Prometheus)"
  type        = bool
}
