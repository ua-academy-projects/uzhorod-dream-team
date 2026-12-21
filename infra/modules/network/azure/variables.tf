variable "name" {
  description = "Name prefix for the resource group, virtual network and subnets."
  type        = string
}
variable "region" {
  description = "Azure region, e.g. swedencentral."
  type        = string
}
variable "cidr" {
  description = "Virtual network address space."
  type        = string
}
variable "vm_subnet" {
  description = "Subnet for the VMs and the bastion."
  type        = string
}
variable "aks_subnet" {
  description = "Subnet for the AKS nodes, or null without AKS. No NSG of ours: AKS manages its own."
  type        = string
  default     = null
}
