# `modules/secrets/aws`

Secrets Manager secret per service holding its environment.

## Usage

As called from `terraform/modules/secrets/main.tf` (the root calls `module "secrets"`):

```hcl
module "aws" {
  source   = "./aws"
  count    = var.aws == null ? 0 : 1
  name     = var.aws.name
  services = var.aws.services
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `name` | `string` | yes | Name prefix for the secrets. |
| `services` | `set(string)` | yes | Services that get their own environment secret. |

## Outputs

| Name | Description |
|---|---|
| `arns` | Secrets Manager secret ARNs keyed by service. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
