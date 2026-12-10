# `modules/secrets/gcp`

Secret Manager secret and VM service account per service; each account may read only its own secret.

## Usage

As called from `terraform/modules/secrets/main.tf` (the root calls `module "secrets"`):

```hcl
module "gcp" {
  source = "./gcp"
  count  = var.gcp == null ? 0 : 1
  config = var.gcp.config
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
