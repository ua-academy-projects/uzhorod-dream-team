variable "name" {
  description = "Name prefix for the RDS instance and subnet group."
  type        = string
}
variable "database_name" {
  description = "Initial PostgreSQL database name."
  type        = string
}
variable "subnet_ids" {
  description = "Private subnets for the RDS subnet group."
  type        = list(string)
}
variable "security_group_id" {
  description = "Security group attached to the RDS instance."
  type        = string
}
variable "instance_class" {
  description = "RDS instance class; null uses the module default."
  type        = string
}
variable "allocated_storage" {
  description = "Storage in GiB; null uses the module default."
  type        = number
}
variable "port" {
  description = "PostgreSQL port."
  type        = number
}
