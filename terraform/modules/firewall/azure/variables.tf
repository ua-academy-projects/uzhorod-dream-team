variable "name" {
  description = "Name prefix."
  type        = string
}
variable "location" {
  description = "Azure region."
  type        = string
}
variable "resource_group_name" {
  description = "Resource group of the network."
  type        = string
}
variable "vm_subnet" {
  description = "VM subnet CIDR (the target of flows to \"*\")."
  type        = string
}
variable "vm_subnet_id" {
  description = "VM subnet the security group is attached to."
  type        = string
}
variable "roles" {
  description = "Roles of the Azure VMs (bastion included); one application security group each."
  type        = set(string)
}
variable "flows" {
  description = "network_flows that apply to Azure, with port numbers (from vm-config)."
  type = list(object({
    name     = string
    from     = list(string)
    to       = list(string)
    protocol = string
    ports    = list(number)
  }))
}
variable "admin_cidrs" {
  description = "Operator addresses allowed to SSH to the bastion."
  type        = list(string)
}
variable "bastion_ssh_port" {
  description = "SSH port of the bastion."
  type        = number
}
