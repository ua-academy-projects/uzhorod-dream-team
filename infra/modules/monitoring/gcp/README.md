# `modules/monitoring/gcp`

Cloud Monitoring from `monitoring.json`: Ops Agent IAM, utilization alerts, UI uptime check and alert, nginx 5xx log-based metric and alert, overview dashboard.

## Usage

As called from `terraform/modules/monitoring/main.tf` (the root calls `module "monitoring"`):

```hcl
module "gcp" {
  source                 = "./gcp"
  count                  = var.gcp == null ? 0 : 1
  config                 = var.gcp.config
  monitoring             = var.gcp.monitoring
  instance_ids           = var.gcp.instance_ids
  service_account_emails = var.gcp.service_account_emails
  public_ips             = var.gcp.public_ips
  uptime_host            = var.gcp.uptime_host
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Shared project and Cloud SQL resource settings. |
| `instance_ids` | `map(string)` | yes | Numeric GCE instance IDs keyed by VM resource key. |
| `service_account_emails` | `map(string)` | yes | VM service accounts that get metric/log writer roles for the Ops Agent. |
| `public_ips` | `map(string)` | yes | Public IPs keyed by VM resource key; the UI IP is the default uptime target. |
| `uptime_host` | `string` | no | Optional public UI hostname/IP, including a UI hosted outside GCP. |
| `monitoring` | `object(...)` | yes | All monitoring settings from the root monitoring.json. |

## Outputs

| Name | Description |
|---|---|
| `dashboard_id` | ID of the overview dashboard, or null. |
| `notification_channel` | Name of the email notification channel, or null. |
| `uptime_check_id` | ID of the UI uptime check, or null. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
