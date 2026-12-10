# `modules/database/gcp`

Cloud SQL PostgreSQL with private IP through private services access, plus `cloudsql.client` for the service accounts that connect.

## Usage

As called from `terraform/main.tf`:

```hcl
module "gcp_sql" {
  count                  = try(local.infrastructure.clouds.gcp.cloud_sql.managed, false) ? 1 : 0
  source                 = "./modules/database/gcp"
  config                 = local.gcp_config
  network_id             = module.network.gcp_network_id
  service_account_emails = try(module.gcp_secrets[0].service_account_emails, {})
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
