variable "principal_ids" {
  description = "Managed identity per VM (modules/compute/azure)."
  type        = map(string)
}
variable "secret_readers" {
  description = "VMs (resource keys) that read their service secret."
  type        = set(string)
}
variable "image_readers" {
  description = "VMs (resource keys) with the read_images permission."
  type        = set(string)
}
variable "key_vault_id" {
  description = "Key Vault ID."
  type        = string
}
variable "registry_id" {
  description = "Container registry ID."
  type        = string
}
