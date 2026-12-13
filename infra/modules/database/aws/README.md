# `modules/database/aws`

Optional RDS PostgreSQL instance in private subnets with an RDS-managed master secret.

## Usage

As called from `terraform/modules/database/main.tf` (the root calls `module "database"`):

```hcl
module "aws" {
  source            = "./aws"
  count             = var.aws == null ? 0 : 1
  name              = var.aws.name
  database_name     = var.aws.database_name
  subnet_ids        = var.aws.subnet_ids
  security_group_id = var.aws.security_group_id
  size              = var.aws.size
  allocated_storage = var.aws.allocated_storage
  port              = var.aws.port
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `name` | `string` | yes | Name prefix for the RDS instance and subnet group. |
| `database_name` | `string` | yes | Initial PostgreSQL database name. |
| `subnet_ids` | `list(string)` | yes | Private subnets for the RDS subnet group. |
| `security_group_id` | `string` | yes | Security group attached to the RDS instance. |
| `size` | `string` | yes | Cloud-neutral size word: micro, small or medium. |
| `sizes` | `map(string)` | no | RDS instance class per size word (default db.t4g.micro/small/medium). |
| `allocated_storage` | `number` | yes | Storage in GiB; null uses the module default. |
| `port` | `number` | yes | PostgreSQL port. |

## Outputs

| Name | Description |
|---|---|
| `address` | RDS endpoint hostname. |
| `master_secret_arn` | ARN of the RDS-managed Secrets Manager secret with the master password. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
