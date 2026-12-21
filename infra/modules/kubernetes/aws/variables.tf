variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "network_id" {
  type = string
}

variable "vpc_cidr" {
  description = "Who may reach the API (port 443): the whole VPC"
  type        = string
}

variable "subnet_ids" {
  description = "Two private subnets in two zones (the VMs' and the database's): EKS puts the API's addresses in them"
  type        = list(string)
}

variable "node_subnet_id" {
  description = "The VMs' private subnet: the nodes, and the pods (the VPC CNI gives them its addresses); the internet through the bastion"
  type        = string
}

variable "nodes" {
  description = "worker => its node group of one node: { size, disk_gb, roles, secrets }, each with its own IAM role"
  type = map(object({
    size    = string
    disk_gb = number
    roles   = list(string)
    secrets = list(string)
  }))
}

variable "secret_ids" {
  description = "secret => its ARN (modules/secrets)"
  type        = map(string)
}
