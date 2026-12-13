variable "gcp_config" {
  description = "Merged GCP settings from config.json, or null when no GCP VM exists."
  type        = any
}
variable "aws_config" {
  description = "Merged AWS settings from config.json."
  type        = any
}
variable "gcp_subnet_id" {
  description = "GCP subnetwork for all GCP VMs."
  type        = string
}
variable "gcp_service_accounts" {
  description = "Service account emails keyed by GCP VM resource key."
  type        = map(string)
}
variable "gcp_router_enabled" {
  description = "Create the GCP bastion as an intercloud subnet router."
  type        = bool
}
variable "aws_instances" {
  description = "Resolved AWS VM settings keyed by VM resource key."
  type        = any
}
variable "aws_images" {
  description = "AMI lookup settings (owner and name pattern) keyed by image key."
  type        = any
}
variable "aws_subnet_ids" {
  description = "AWS subnet IDs keyed by subnet name."
  type        = map(string)
}
variable "aws_security_group_ids" {
  description = "AWS security group IDs keyed by network group."
  type        = map(string)
}
variable "aws_profiles" {
  description = "IAM instance profile names keyed by AWS VM resource key."
  type        = map(string)
}
variable "aws_bastion_security_group_id" {
  description = "Security group of the AWS bastion."
  type        = string
}
variable "aws_router_enabled" {
  description = "Create the AWS bastion as an intercloud subnet router."
  type        = bool
}
variable "gcp_peer_cidr" {
  description = "GCP subnet CIDR routed through the AWS router; null without intercloud routing."
  type        = string
  default     = null
}

variable "aws_intercloud_ports" {
  description = "Application ports allowed from GCP into AWS."
  type        = set(number)
  default     = []
}

variable "azure" {
  description = "Azure VMs and their placement, or null."
  type = object({
    location                       = string
    resource_group_name            = string
    subnet_id                      = string
    application_security_group_ids = map(string)
    instances                      = any
    bastion                        = any
    images                         = any
    admin_user                     = string
    ssh_public_key                 = string
  })
  default = null
}
