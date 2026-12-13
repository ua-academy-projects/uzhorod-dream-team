# `modules/dns`

Optional DNS records for VMs; delegates to `dns/gcp` (Cloud DNS) and `dns/aws` (Route 53).

Cloud implementations: [`aws`](aws/), [`gcp`](gcp/).

## Usage

As called from `terraform/main.tf`:

```hcl
module "dns" {
  source          = "./modules/dns"
  gcp_config      = try(local.infrastructure.clouds.gcp.dns, null)
  aws_config      = try(local.infrastructure.clouds.aws.dns, null)
  gcp_private_ips = module.compute.gcp_private_ips
  gcp_public_ips  = module.compute.gcp_public_ips
  aws_private_ips = module.compute.aws_private_ips
  aws_public_ips  = module.compute.aws_public_ips
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `gcp_config` | `any` | no | Cloud DNS settings, or null to skip GCP records. |
| `aws_config` | `any` | no | Route 53 settings, or null to skip AWS records. |
| `gcp_private_ips` | `map(string)` | yes | Private IPs of GCP VMs keyed by VM resource key. |
| `gcp_public_ips` | `map(string)` | yes | Public IPs of GCP VMs keyed by VM resource key. |
| `aws_private_ips` | `map(string)` | yes | Private IPs of AWS VMs keyed by VM resource key. |
| `aws_public_ips` | `map(string)` | yes | Public IPs of AWS VMs keyed by VM resource key. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
