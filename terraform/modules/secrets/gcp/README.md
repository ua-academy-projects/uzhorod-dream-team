# `modules/secrets/gcp`

Secret Manager secret and VM service account per service; each account may read only its own secret.

## Usage

As called from `terraform/main.tf`:

```hcl
module "gcp_secrets" {
  count  = local.gcp_application_resources ? 1 : 0
  source = "./modules/secrets/gcp"
  config = local.gcp_config
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Shared configuration; this module selects its own settings. |

## Outputs

| Name | Description |
|---|---|
| `service_account_emails` | Per-service VM service account emails keyed by service. |
| `env_secret_ids` | Secret Manager secret IDs with each service environment, keyed by service. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
