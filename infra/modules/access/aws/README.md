# `modules/access/aws`

Per-service IAM roles and instance profiles for EC2: each service may read only its own secret and pull only its own ECR images, and is managed through SSM.

## Usage

As called from `terraform/modules/access/main.tf` (the root calls `module "access"`):

```hcl
module "aws" {
  source          = "./aws"
  count           = var.aws == null ? 0 : 1
  name            = var.aws.name
  services        = var.aws.services
  secret_arns     = var.aws.secret_arns
  repository_arns = var.aws.repository_arns
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `name` | `string` | yes | Name prefix for IAM roles and instance profiles. |
| `services` | `set(string)` | yes | Services that get their own IAM role and instance profile. |
| `secret_arns` | `map(string)` | yes | Secrets Manager ARNs keyed by service; each role may read only its own secret. |
| `repository_arns` | `map(string)` | yes | ECR repository ARNs keyed by service; each role may pull only its own images. |

## Outputs

| Name | Description |
|---|---|
| `profiles` | IAM instance profile names keyed by service. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
