# `modules/access/aws`

Per-service IAM roles and instance profiles for EC2: each service may read only its own secret and pull only its own ECR images, and is managed through SSM.

## Usage

As called from `terraform/main.tf`:

```hcl
module "aws_iam" {
  count           = length(local.aws_services) > 0 ? 1 : 0
  source          = "./modules/access/aws"
  name            = local.aws_config.name
  services        = local.aws_services
  secret_arns     = module.aws_secrets[0].arns
  repository_arns = try(module.aws_registry[0].arns, {})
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
