# `modules/network/aws`

VPC, public and private subnets, internet gateway, NAT gateway and route tables.

## Usage

As called from `terraform/modules/network/main.tf`:

```hcl
module "aws" {
  source          = "./aws"
  count           = var.aws_config == null ? 0 : 1
  name            = var.aws_config.network.name
  vpc_cidr        = var.aws_config.network.cidr
  public_subnets  = var.aws_config.network.public_subnets
  private_subnets = var.aws_config.network.private_subnets
  nat_subnet      = var.aws_config.network.nat_subnet
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `name` | `string` | yes | Name prefix for network resources. |
| `vpc_cidr` | `string` | yes | VPC CIDR block. |
| `public_subnets` | `map(object({ cidr = string, zone = string }))` | yes | Public subnets keyed by name: CIDR and availability zone. |
| `private_subnets` | `map(object({ cidr = string, zone = string }))` | yes | Private subnets keyed by name: CIDR and availability zone. |
| `nat_subnet` | `string` | yes | Public subnet that hosts the NAT gateway. |

## Outputs

| Name | Description |
|---|---|
| `vpc_id` | VPC ID. |
| `public_subnet_ids` | Public subnet IDs keyed by subnet name. |
| `private_subnet_ids` | Private subnet IDs keyed by subnet name. |
| `route_table_ids` | Route table IDs keyed by "public"/"private". |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
