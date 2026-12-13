# `modules/compute/aws`

EC2 VMs from the resolved config, AMIs looked up by owner and name pattern, EBS data volumes, and the bastion/Tailscale subnet router when private intercloud routing is on.

## Usage

As called from `terraform/modules/compute/main.tf`:

```hcl
module "aws" {
  count              = length(var.aws_instances) > 0 ? 1 : 0
  source             = "./aws"
  name               = var.aws_config.name
  region             = var.aws_config.region
  instances          = var.aws_instances
  images             = var.aws_images
  subnet_ids         = var.aws_subnet_ids
  security_group_ids = var.aws_security_group_ids
  profiles           = var.aws_profiles
  bastion            = var.aws_config.compute.bastion
  router_enabled     = var.aws_router_enabled
  peer_cidr          = var.gcp_peer_cidr
  intercloud_ports   = var.aws_intercloud_ports
  bastion_sg_id      = var.aws_bastion_security_group_id
  network_cidrs      = [for subnet in values(var.aws_config.network.private_subnets) : subnet.cidr]
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `name` | `string` | yes | Name prefix for EC2 instances and related resources. |
| `instances` | `map(object(...))` | yes | Resolved EC2 VM settings keyed by VM resource key. |
| `region` | `string` | no | AWS provider region, used to validate optional per-VM region overrides. |
| `images` | `map(object(...))` | yes | AWS AMI selectors keyed by the image alias used by each VM. |
| `bastion_sg_id` | `string` | yes | Security group ID attached to the AWS bastion. |
| `router_enabled` | `bool` | yes | Turn the bastion into a Tailscale subnet router for private intercloud traffic. |
| `peer_cidr` | `string` | no | GCP subnet CIDR reachable through the router; null without intercloud routing. |
| `intercloud_ports` | `set(number)` | no | Application ports allowed between the clouds. |
| `network_cidrs` | `list(string)` | yes | AWS private subnet CIDRs advertised by the router. |
| `bastion` | `object(...)` | yes | AWS bastion settings: instance type, image key, subnet, Tailscale auth secret and boot disk. |
| `subnet_ids` | `map(string)` | yes | Subnet IDs keyed by subnet name from config.json. |
| `security_group_ids` | `map(string)` | yes | Security group IDs keyed by network group. |
| `profiles` | `map(string)` | yes | IAM instance profile names keyed by VM resource key. |

## Outputs

| Name | Description |
|---|---|
| `ids` | EC2 instance IDs keyed by VM resource key. |
| `private_ips` | Private IPv4 addresses keyed by VM resource key. |
| `private_dns_names` | EC2 private DNS names keyed by VM resource key. |
| `public_ips` | Elastic IP addresses of public VMs, keyed by VM resource key. |
| `data_disk_ids` | EBS data volume IDs keyed by "<vm>/<disk>". |
| `bastion_private_ip` | Private IPv4 address of the AWS bastion/router, or null when it is not created. |
| `bastion_network_interface_id` | Primary ENI of the AWS bastion, used as the next hop for intercloud routes. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
