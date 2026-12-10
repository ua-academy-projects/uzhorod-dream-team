# `modules/compute`

Cloud-neutral entry point for VMs: passes GCP VMs to `compute/gcp` and AWS VMs to `compute/aws`, and merges their outputs.

Cloud implementations: [`aws`](aws/), [`gcp`](gcp/).

## Usage

As called from `terraform/main.tf`:

```hcl
module "compute" {
  source                        = "./modules/compute"
  gcp_config                    = local.gcp_network_enabled ? local.gcp_config : null
  aws_config                    = local.aws_config
  gcp_subnet_id                 = module.network.gcp_subnet_id
  gcp_service_accounts          = merge(try(module.gcp_secrets[0].service_account_emails, {}), { for key in local.k3s_node_keys : key => module.gcp_kubernetes_nodes[0].email if local.k3s_node_identity })
  gcp_router_enabled            = local.intercloud_enabled
  aws_instances                 = local.aws_instances
  aws_images                    = local.aws_config.compute.images
  aws_subnet_ids                = module.network.aws_subnet_ids
  aws_security_group_ids        = module.firewall.aws_security_group_ids
  aws_profiles                  = try(module.aws_iam[0].profiles, {})
  aws_bastion_security_group_id = module.firewall.aws_bastion_security_group_id
  aws_router_enabled            = local.intercloud_enabled
  gcp_peer_cidr                 = local.intercloud_enabled ? local.infrastructure.clouds.gcp.network.subnet.cidr : null
  aws_intercloud_ports          = local.intercloud_enabled ? toset([for key in local.infrastructure.intercloud.allowed_ports : local.application.ports[key]]) : toset([])
  depends_on                    = [module.firewall, module.network]
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `gcp_config` | `any` | yes | Merged GCP settings from config.json, or null when no GCP VM exists. |
| `aws_config` | `any` | yes | Merged AWS settings from config.json. |
| `gcp_subnet_id` | `string` | yes | GCP subnetwork for all GCP VMs. |
| `gcp_service_accounts` | `map(string)` | yes | Service account emails keyed by GCP VM resource key. |
| `gcp_router_enabled` | `bool` | yes | Create the GCP bastion as an intercloud subnet router. |
| `aws_instances` | `any` | yes | Resolved AWS VM settings keyed by VM resource key. |
| `aws_images` | `any` | yes | AMI lookup settings (owner and name pattern) keyed by image key. |
| `aws_subnet_ids` | `map(string)` | yes | AWS subnet IDs keyed by subnet name. |
| `aws_security_group_ids` | `map(string)` | yes | AWS security group IDs keyed by network group. |
| `aws_profiles` | `map(string)` | yes | IAM instance profile names keyed by AWS VM resource key. |
| `aws_bastion_security_group_id` | `string` | yes | Security group of the AWS bastion. |
| `aws_router_enabled` | `bool` | yes | Create the AWS bastion as an intercloud subnet router. |
| `gcp_peer_cidr` | `string` | no | GCP subnet CIDR routed through the AWS router; null without intercloud routing. |
| `aws_intercloud_ports` | `set(number)` | no | Application ports allowed from GCP into AWS. |

## Outputs

| Name | Description |
|---|---|
| `gcp_instance_ids` | Terraform IDs of GCP VMs keyed by VM resource key. |
| `gcp_numeric_instance_ids` | Numeric GCE instance IDs keyed by VM resource key, for monitoring filters. |
| `gcp_public_ips` | Public IPs of GCP VMs that have one, keyed by VM resource key. |
| `aws_instance_ids` | EC2 instance IDs keyed by VM resource key. |
| `aws_public_ips` | Public IPs of AWS VMs that have one, keyed by VM resource key. |
| `aws_private_ips` | Private IPs of AWS VMs keyed by VM resource key. |
| `gcp_private_ips` | Private IPs of GCP VMs keyed by VM resource key. |
| `gcp_private_dns_names` | GCE internal DNS names keyed by VM resource key. |
| `aws_private_dns_names` | EC2 private DNS names keyed by VM resource key. |
| `gcp_bastion_private_ip` | Private IP of the GCP bastion/router, or null. |
| `aws_bastion_private_ip` | Private IP of the AWS bastion/router, or null. |
| `aws_bastion_network_interface_id` | ENI of the AWS bastion used as the intercloud route target, or null. |
| `gcp_instance_links` | Self link, zone and private IP of each GCP VM, keyed by VM resource key. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
