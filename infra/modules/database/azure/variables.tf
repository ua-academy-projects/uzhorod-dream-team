variable "name" {
  description = "Name prefix."
  type        = string
}
variable "suffix" {
  description = "Short stable suffix that makes the server name unique."
  type        = string
}
variable "location" {
  description = "Azure region."
  type        = string
}
variable "resource_group_name" {
  description = "Resource group."
  type        = string
}
variable "vnet_id" {
  description = "VM network ID: peered with the database network and linked to the private DNS zone."
  type        = string
}
variable "region" {
  description = "Region of the server and its network (may differ from the VMs)."
  type        = string
}
variable "cidr" {
  description = "Address space of the database network, peered with the VM network."
  type        = string
}
variable "vnet_name" {
  description = "VM network name (for the peering)."
  type        = string
}
variable "database_name" {
  description = "Application database."
  type        = string
}
variable "size" {
  description = "Cloud-neutral size word: micro, small or medium."
  type        = string
  validation {
    condition     = contains(["micro", "small", "medium"], var.size)
    error_message = "Azure database size must be micro, small or medium."
  }
}
variable "postgres_version" {
  description = "PostgreSQL major version."
  type        = string
}
variable "storage_gb" {
  description = "Storage in GiB (32 or more)."
  type        = number
}
variable "key_vault_id" {
  description = "Key Vault that receives the admin password."
  type        = string
}
variable "key_vault_writer" {
  description = "Role assignment that lets Terraform write to the vault (ordering only)."
  type        = string
}
variable "zone" {
  description = "Availability zone (1, 2 or 3) at creation; null lets Azure choose. Later changes are ignored."
  type        = string
  default     = null
}
