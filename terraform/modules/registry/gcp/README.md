# `modules/registry/gcp`

Artifact Registry Docker repository with immutable tags, reader access for service accounts and writer access for publishers.

## Usage

As called from `terraform/modules/registry/main.tf` (the root calls `module "registry"`):

```hcl
module "gcp" {
  source                 = "./gcp"
  count                  = var.gcp == null ? 0 : 1
  config                 = var.gcp.config
  service_account_emails = var.gcp.service_account_emails
  services               = var.gcp.services
  publishers             = var.gcp.publishers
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
