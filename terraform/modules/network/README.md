# `modules/network`

Cloud-neutral entry point for networks: VPC/subnet/NAT in GCP and VPC/subnets/NAT/routes in AWS.

Cloud implementations: [`aws`](aws/), [`gcp`](gcp/).

## Usage

As called from `terraform/main.tf`:

```hcl
module "network" {
  source     = "./modules/network"
  gcp_config = local.gcp_network_enabled ? local.gcp_config : null
  aws_config = local.aws_network_enabled ? local.aws_config : null
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `gcp_config` | `any` | no | Resolved GCP configuration, or null when GCP is unused. |
| `aws_config` | `any` | no | Resolved AWS configuration, or null when AWS is unused. |

## Outputs

| Name | Description |
|---|---|
| `gcp_network_id` | GCP VPC network ID, or null. |
| `gcp_subnet_id` | GCP subnetwork ID, or null. |
| `aws_vpc_id` | AWS VPC ID, or null. |
| `aws_subnet_ids` | All AWS subnet IDs keyed by subnet name. |
| `aws_subnet_zones` | Availability zone of each AWS subnet, keyed by subnet name. |
| `aws_route_table_ids` | AWS route table IDs keyed by "public"/"private". |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
