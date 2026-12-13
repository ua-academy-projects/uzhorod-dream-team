# `modules/network/gcp`

VPC network, subnet and Cloud NAT for VMs without public IPs.

## Usage

As called from `terraform/modules/network/main.tf`:

```hcl
module "gcp" {
  source = "./gcp"
  count  = var.gcp_config == null ? 0 : 1
  config = var.gcp_config
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Shared configuration; this module selects its own settings. |

## Outputs

| Name | Description |
|---|---|
| `network_id` | VPC ID |
| `subnet_id` | Subnetwork ID |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
