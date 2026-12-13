# `modules/firewall/gcp`

GCP firewall rules: edge rules from `clouds.gcp.firewall.rules` plus the rules `modules/vm-config` generates from `network_flows` (ports by key or number; `requires` gates database/hybrid flows) and intercloud ingress from AWS subnets.

## Usage

As called from `terraform/modules/firewall/main.tf`:

```hcl
module "gcp" {
  source     = "./gcp"
  count      = var.gcp_config == null ? 0 : 1
  config     = var.gcp_config
  network_id = var.gcp_network_id
  peer_cidrs = var.gcp_peer_cidrs
  peer_ports = var.intercloud_ports
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Shared configuration; this module selects its own settings. |
| `network_id` | `string` | yes | VPC network the firewall rules belong to. |
| `peer_cidrs` | `list(string)` | no | AWS subnet CIDRs allowed in for intercloud traffic. |
| `peer_ports` | `set(number)` | no | Application ports allowed from AWS. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
