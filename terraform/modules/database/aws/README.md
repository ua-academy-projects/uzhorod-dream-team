# `modules/database/aws`

Optional RDS PostgreSQL instance in private subnets with an RDS-managed master secret.

## Usage

As called from `terraform/main.tf`:

```hcl
module "aws_database" {
  count             = local.aws_config.database.provider == "rds" ? 1 : 0
  source            = "./modules/database/aws"
  name              = local.aws_config.name
  database_name     = local.aws_config.database.name
  subnet_ids        = [for key in keys(local.aws_config.network.private_subnets) : module.network.aws_subnet_ids[key]]
  security_group_id = module.firewall.aws_security_group_ids["database"]
  instance_class    = try(local.aws_config.database.instance_class, null)
  allocated_storage = try(local.aws_config.database.allocated_storage, null)
  port              = local.application.ports.postgres
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `name` | `string` | yes | Name prefix for the RDS instance and subnet group. |
| `database_name` | `string` | yes | Initial PostgreSQL database name. |
| `subnet_ids` | `list(string)` | yes | Private subnets for the RDS subnet group. |
| `security_group_id` | `string` | yes | Security group attached to the RDS instance. |
| `instance_class` | `string` | yes | RDS instance class; null uses the module default. |
| `allocated_storage` | `number` | yes | Storage in GiB; null uses the module default. |
| `port` | `number` | yes | PostgreSQL port. |

## Outputs

| Name | Description |
|---|---|
| `address` | RDS endpoint hostname. |
| `master_secret_arn` | ARN of the RDS-managed Secrets Manager secret with the master password. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
