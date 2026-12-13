# monitoring

Monitoring from `monitoring.json`.

- `gcp/`: Ops Agent dashboard, alert policies, a log-based HTTP error metric and an uptime check (resources split by topic into files).
- `aws/`: CloudWatch alarms with an SNS e-mail topic.

Each child runs only when its input is not `null`.

## Inputs

| Name | Description |
|---|---|
| `gcp` | Cloud Monitoring dashboard, alerts and uptime check, or null. |
| `aws` | CloudWatch alarms, or null. |

## Outputs

| Name | Description |
|---|---|
| `gcp_dashboard_id` | GCP: dashboard ID, or null. |
| `aws_topic_arn` | AWS: SNS topic ARN of the alarms, or null. |
