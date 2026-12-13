# `modules/database/gcp`

Cloud SQL PostgreSQL with private IP through private services access, plus `cloudsql.client` for the service accounts that connect.

## Usage

As called from `terraform/modules/database/main.tf` (the root calls `module "database"`):

```hcl
module "gcp" {
  source                 = "./gcp"
  count                  = var.gcp == null ? 0 : 1
  config                 = var.gcp.config
  network_id             = var.gcp.network_id
  service_account_emails = var.gcp.service_account_emails
  client_services        = var.gcp.client_services
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Shared configuration; this module selects its own settings. |
| `network_id` | `string` | yes | VPC network peered with Cloud SQL private services access. |
| `service_account_emails` | `map(string)` | yes | Service accounts keyed by service that need the Cloud SQL client role. |

## Outputs

| Name | Description |
|---|---|
| `connection_name` | Cloud SQL connection name (project:region:instance) for the connector, or null. |
| `private_ip` | Cloud SQL private IP address, or null. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
