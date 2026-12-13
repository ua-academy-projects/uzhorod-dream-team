# `modules/secrets/aws`

Secrets Manager secret per service holding its environment.

## Usage

As called from `infra/modules/secrets/main.tf` (the root calls `module "secrets"`):

```hcl
module "aws" {
  source   = "./aws"
  count    = var.aws == null ? 0 : 1
  secret_names = var.aws.secret_names
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `secret_names` | `map(string)` | yes | Environment secret name per service, from `modules/vm-config` (`<clouds.aws.name>/<service>/env`). |

## Outputs

| Name | Description |
|---|---|
| `arns` | Secrets Manager secret ARNs keyed by service. |

Used from the root module in `infra/main.tf`; all settings come from `config.json`.
