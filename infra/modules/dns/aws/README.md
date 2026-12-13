# `modules/dns/aws`

Route 53 records for VM private/public addresses.

## Usage

As called from `terraform/modules/dns/main.tf`:

```hcl
module "aws" {
  count       = var.aws_config == null ? 0 : 1
  source      = "./aws"
  config      = var.aws_config
  private_ips = var.aws_private_ips
  public_ips  = var.aws_public_ips
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Route 53 settings from clouds.aws.dns. |
| `private_ips` | `map(string)` | yes | Private IPs keyed by VM resource key, for private records. |
| `public_ips` | `map(string)` | yes | Public IPs keyed by VM resource key, for public records. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
