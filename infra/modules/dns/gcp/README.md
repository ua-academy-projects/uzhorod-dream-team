# `modules/dns/gcp`

Cloud DNS records for VM private/public addresses.

## Usage

As called from `terraform/modules/dns/main.tf`:

```hcl
module "gcp" {
  count       = var.gcp_config == null ? 0 : 1
  source      = "./gcp"
  config      = var.gcp_config
  private_ips = var.gcp_private_ips
  public_ips  = var.gcp_public_ips
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Cloud DNS settings from clouds.gcp.dns. |
| `private_ips` | `map(string)` | yes | Private IPs keyed by VM resource key, for private records. |
| `public_ips` | `map(string)` | yes | Public IPs keyed by VM resource key, for public records. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
