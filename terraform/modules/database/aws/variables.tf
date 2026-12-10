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
variable "size" {
  description = "Cloud-neutral database size word, translated by var.sizes."
  type        = string
  validation {
    condition     = contains(["micro", "small", "medium"], var.size)
    error_message = "RDS size must be micro, small or medium."
  }
}
variable "sizes" {
  description = "RDS instance class for each cloud-neutral database size word."
  type        = map(string)
  default = {
    micro  = "db.t4g.micro"
    small  = "db.t4g.small"
    medium = "db.t4g.medium"
  }
}
variable "allocated_storage" {
  description = "Storage in GiB; null uses the module default."
  type        = number
}
variable "port" {
  description = "PostgreSQL port."
  type        = number
}
