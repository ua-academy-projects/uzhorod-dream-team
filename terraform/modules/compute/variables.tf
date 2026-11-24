variable "gcp_config" { type = any }
variable "aws_config" { type = any }
variable "gcp_subnet_id" { type = string }
variable "gcp_service_accounts" { type = map(string) }
variable "aws_instances" { type = any }
variable "aws_subnet_ids" { type = map(string) }
variable "aws_security_group_ids" { type = map(string) }
variable "aws_profiles" { type = map(string) }
