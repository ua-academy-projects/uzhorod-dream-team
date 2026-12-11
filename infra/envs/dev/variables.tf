variable "project_id" {
  description = "The GCP project (TF_VAR_project_id in infra/bootstrap/gcp/terraform.env)"
  type        = string
}

variable "my_ip" {
  description = "Your public IPv4: only it may SSH to the bastion"
  type        = string
}

variable "aws_account_id" {
  description = "The only AWS account Terraform may work in (TF_VAR_aws_account_id, written by bootstrap.sh); empty = AWS not set up"
  type        = string
  default     = ""
}

variable "azure_subscription_id" {
  description = "The only Azure subscription Terraform may work in (TF_VAR_azure_subscription_id, written by bootstrap.sh); empty = Azure not set up"
  type        = string
  default     = ""
}
