# `modules/registry/gcp`

Artifact Registry Docker repository with immutable tags, reader access for service accounts and writer access for publishers.

## Usage

As called from `terraform/main.tf`:

```hcl
module "gcp_registry" {
  count                  = local.gcp_application_resources ? 1 : 0
  source                 = "./modules/registry/gcp"
  config                 = local.gcp_config
  service_account_emails = module.gcp_secrets[0].service_account_emails
  publishers             = var.image_publishers
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Shared configuration; this module selects its own settings. |
| `service_account_emails` | `map(string)` | yes | Service accounts keyed by service that may pull images. |
| `publishers` | `set(string)` | yes | IAM principals allowed to push images. |

## Outputs

| Name | Description |
|---|---|
| `url` | Docker registry path of the Artifact Registry repository. |
| `repository` | Location and name of the application Docker repository. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
