variable "name" {
  description = "Name prefix for ECR repositories."
  type        = string
}
variable "services" {
  description = "Services that get an ECR repository."
  type        = set(string)
}
