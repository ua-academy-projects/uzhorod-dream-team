variable "config_file" {
  description = "Configuration, relative to the root module or absolute. Another file only to try a scenario with terraform plan: Ansible reads config.json (or $OSM_CONFIG)."
  type        = string
  default     = "config.json"
}

# Secrets that do not belong in config.json. Set them in terraform.tfvars (it is in .gitignore) or in the environment
# (TF_VAR_cloudflare_api_token); see terraform.tfvars.example.

variable "cloudflare_api_token" {
  description = "Cloudflare API token for cert-manager (DNS-01); stored in the secret cloudflare-api-token. Without it the secret stays empty."
  type        = string
  sensitive   = true
  default     = null
}

variable "tailscale_oauth_client_id" {
  description = "Tailscale OAuth client (scopes auth_keys and policy_file, tag of config.json tailscale.tag): the auth key of the bastions and the tailnet policy. Without it there is no key and the bastions cannot join."
  type        = string
  default     = null
}

variable "tailscale_oauth_client_secret" {
  type      = string
  sensitive = true
  default   = null
}

variable "aws_role_arn" {
  description = "IAM role Terraform assumes in AWS (created by bootstrap/bootstrap.sh, exported by terraform.env). Null: the AWS credentials of the environment as they are."
  type        = string
  default     = null
}
