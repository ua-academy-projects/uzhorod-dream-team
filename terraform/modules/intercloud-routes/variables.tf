variable "gcp_network_id" {
  description = "GCP VPC network that gets routes to AWS."
  type        = string
}
variable "gcp_cidr" {
  description = "GCP subnet CIDR routed from AWS."
  type        = string
}
variable "gcp_router_ip" {
  description = "Private IP of the GCP router VM, the next hop for AWS CIDRs."
  type        = string
}
variable "aws_route_tables" {
  description = "AWS route table IDs keyed by \"public\"/\"private\"."
  type        = map(string)
}
variable "aws_router_eni" {
  description = "ENI of the AWS router, the next hop for the GCP CIDR."
  type        = string
}
variable "aws_private_cidrs" {
  description = "AWS private subnet CIDRs routed from GCP."
  type        = list(string)
}

terraform {
  required_providers {
    aws    = { source = "hashicorp/aws" }
    google = { source = "hashicorp/google" }
  }
}
