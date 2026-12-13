variable "location" {
  description = "Azure region."
  type        = string
}
variable "resource_group_name" {
  description = "Resource group for the VMs."
  type        = string
}
variable "subnet_id" {
  description = "VM subnet."
  type        = string
}
variable "application_security_group_ids" {
  description = "Application security group ID per role (modules/firewall/azure)."
  type        = map(string)
}
variable "instances" {
  description = "Azure VMs from vm-config, keyed by resource key."
  type = map(object({
    name         = string
    role         = string
    machine_type = string
    image        = string
    zone         = optional(string)
    network_ip   = optional(string)
    public_ip    = bool
    groups       = list(string)
    boot_disk    = object({ size_gb = number, type = string })
    data_disks   = map(object({ size_gb = number, type = string }))
  }))
}
variable "bastion" {
  description = "The bastion from vm-config, or null."
  type = object({
    name         = string
    role         = string
    machine_type = string
    image        = string
    zone         = optional(string)
    network_ip   = string
    ssh_port     = number
    boot_disk    = object({ size_gb = number, type = string })
  })
}
variable "images" {
  description = "clouds.azure.compute.images: OS word to marketplace image."
  type        = map(object({ publisher = string, offer = string, sku = string, version = optional(string) }))
}
variable "admin_user" {
  description = "Login user created on every VM."
  type        = string
}
variable "ssh_public_key" {
  description = "Operator SSH public key for admin_user."
  type        = string
}
