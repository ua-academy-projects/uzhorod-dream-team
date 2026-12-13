variable "name" {
  description = "Name prefix for the secrets."
  type        = string
}
variable "services" {
  description = "Services that get their own environment secret."
  type        = set(string)
}
