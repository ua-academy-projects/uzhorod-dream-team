variable "secret_names" {
  description = "Environment secret name per service (from modules/vm-config)."
  type        = map(string)
}
