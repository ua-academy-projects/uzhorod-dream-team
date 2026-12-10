# `modules/secrets/aws`

Secrets Manager secret per service holding its environment.

## Usage

As called from `terraform/main.tf`:

```hcl
module "aws_secrets" {
  count    = length(local.aws_services) > 0 ? 1 : 0
  source   = "./modules/secrets/aws"
  name     = local.aws_config.name
  services = local.aws_services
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
