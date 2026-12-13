# `modules/registry/aws`

ECR repositories per service.

## Usage

As called from `terraform/modules/registry/main.tf` (the root calls `module "registry"`):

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
| `name` | `string` | yes | Name prefix for ECR repositories. |
| `services` | `set(string)` | yes | Services that get an ECR repository. |

## Outputs

| Name | Description |
|---|---|
| `arns` | ECR repository ARNs keyed by service. |
| `urls` | ECR repository URLs keyed by service. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
