variable "name" {
  description = "Name prefix (letters and digits only)."
  type        = string
}
variable "suffix" {
  description = "Short stable suffix that makes the registry name unique."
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
