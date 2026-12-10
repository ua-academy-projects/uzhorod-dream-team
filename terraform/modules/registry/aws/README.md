# `modules/registry/aws`

ECR repositories per service.

## Usage

As called from `terraform/main.tf`:

```hcl
module "aws_registry" {
  count    = local.aws_application_resources ? 1 : 0
  source   = "./modules/registry/aws"
  name     = local.aws_config.name
  services = toset(["fetcher", "history", "ui"])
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
