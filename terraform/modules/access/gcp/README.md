# `modules/access/gcp`

IAP TCP-forwarding access for the explicitly listed operators, so SSH reaches the bastion without a public IP.

## Usage

As called from `terraform/main.tf`:

```hcl
module "gcp_iap" {
  count      = contains(local.active_vm_clouds, "gcp") ? 1 : 0
  source     = "./modules/access/gcp"
  config     = local.gcp_config
  members    = var.iap_members
  depends_on = [module.compute]
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Shared configuration; this module selects its own settings. |
| `members` | `set(string)` | yes | IAM principals (user:, group:, serviceAccount:) allowed to open IAP tunnels to the bastion. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
