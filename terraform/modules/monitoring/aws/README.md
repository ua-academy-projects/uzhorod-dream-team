# `modules/monitoring/aws`

CloudWatch CPU alarms for EC2 VMs with an SNS email subscription.

## Usage

As called from `terraform/modules/monitoring/main.tf` (the root calls `module "monitoring"`):

```hcl
module "aws" {
  source        = "./aws"
  count         = var.aws == null ? 0 : 1
  name          = var.aws.name
  instance_ids  = var.aws.instance_ids
  email         = var.aws.email
  cpu_threshold = var.aws.cpu_threshold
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
