# `modules/access/gcp`

IAP TCP-forwarding access for the explicitly listed operators, so SSH reaches the bastion without a public IP.

## Usage

As called from `terraform/modules/access/main.tf` (the root calls `module "access"`):

```hcl
module "gcp" {
  source       = "./gcp"
  count        = var.gcp == null ? 0 : 1
  project_id   = var.gcp.project_id
  zone         = var.gcp.zone
  bastion_name = var.gcp.bastion_name
  ssh_port     = var.gcp.ssh_port
  members      = var.gcp.members
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `project_id` | `string` | yes | GCP project of the bastion. |
| `zone` | `string` | yes | Zone of the bastion. |
| `bastion_name` | `string` | yes | Bastion VM name; pass the compute output so the VM exists before its IAM binding. |
| `ssh_port` | `number` | yes | SSH port of the bastion; the IAP binding allows only this destination port. |
| `members` | `set(string)` | yes | IAM principals (user:, group:, serviceAccount:) allowed to open IAP tunnels to the bastion. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
