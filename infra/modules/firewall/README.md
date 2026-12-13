# `modules/firewall`

Cloud-neutral entry point for network access rules: GCP firewall rules and AWS security groups.

Cloud implementations: [`aws`](aws/), [`gcp`](gcp/).

## Usage

As called from `terraform/main.tf`:

```hcl
module "firewall" {
  source         = "./modules/firewall"
  gcp_config     = local.gcp_network_enabled ? local.gcp_config : null
  aws_config     = local.aws_network_enabled ? local.aws_config : null
  gcp_network_id = module.network.gcp_network_id
  aws_vpc_id     = module.network.aws_vpc_id
  aws_instances  = local.aws_instances
  aws_rules      = local.aws_rules
  aws_peer_cidr  = local.intercloud_enabled ? local.infrastructure.clouds.gcp.network.subnet.cidr : null
  gcp_peer_cidrs = local.intercloud_enabled ? [for subnet in values(local.infrastructure.clouds.aws.network.private_subnets) : subnet.cidr] : []
  intercloud_ports = local.intercloud_enabled ? toset([
    for key in local.infrastructure.intercloud.allowed_ports : local.application.ports[key]
  ]) : toset([])
  bastion_enabled = contains(local.active_vm_clouds, "aws")
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `gcp_config` | `any` | no | Resolved GCP configuration, or null when GCP is unused. |
| `aws_config` | `any` | no | Resolved AWS configuration, or null when AWS is unused. |
| `gcp_network_id` | `string` | no | GCP VPC network ID, or null without GCP. |
| `aws_vpc_id` | `string` | no | AWS VPC ID, or null without AWS. |
| `aws_instances` | `any` | no | AWS VM map; rules are limited to endpoints present here. |
| `aws_rules` | `map(object({ source = string, target = string, port = number }))` | no | AWS service-to-service rules keyed by name. |
| `aws_peer_cidr` | `string` | no | GCP subnet CIDR allowed into AWS; null without intercloud routing. |
| `intercloud_ports` | `set(number)` | no | Application ports allowed between the clouds. |
| `bastion_enabled` | `bool` | no | Create the AWS bastion security group. |
| `gcp_peer_cidrs` | `list(string)` | no | AWS subnet CIDRs allowed into GCP. |

## Outputs

| Name | Description |
|---|---|
| `aws_security_group_ids` | AWS security group IDs keyed by network group. |
| `aws_bastion_security_group_id` | Security group of the AWS bastion, or null. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
