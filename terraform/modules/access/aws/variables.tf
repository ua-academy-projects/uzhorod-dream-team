variable "name" {
  description = "Name prefix for IAM roles and instance profiles."
  type        = string
}
variable "services" {
  description = "Services that get their own IAM role and instance profile."
  type        = set(string)
}
variable "secret_arns" {
  description = "Secrets Manager ARNs keyed by service; each role may read only its own secret."
  type        = map(string)
}
variable "repository_arns" {
  description = "ECR repository ARNs keyed by service; each role may pull only its own images."
  type        = map(string)
}
