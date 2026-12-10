# `modules/monitoring/aws`

CloudWatch CPU alarms for EC2 VMs with an SNS email subscription.

## Usage

As called from `terraform/main.tf`:

```hcl
module "aws_monitoring" {
  count         = local.aws_application_resources && local.monitoring.aws.enabled ? 1 : 0
  source        = "./modules/monitoring/aws"
  name          = local.aws_config.name
  instance_ids  = module.compute.aws_instance_ids
  email         = local.monitoring.aws.email
  cpu_threshold = local.monitoring.aws.cpu_threshold
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `name` | `string` | yes | Name prefix for alarms and the SNS topic. |
| `instance_ids` | `map(string)` | yes | EC2 instance IDs keyed by VM resource key. |
| `email` | `string` | yes | Email address subscribed to alarm notifications. |
| `cpu_threshold` | `number` | yes | CPU utilization percentage that triggers an alarm. |

## Outputs

| Name | Description |
|---|---|
| `topic_arn` | SNS topic ARN that receives CloudWatch alarm notifications. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
