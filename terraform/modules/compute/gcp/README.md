# `modules/compute/gcp`

GCE VMs from the resolved config, persistent data disks, static public IPs and the bastion (SSH on a non-standard port, optional Tailscale subnet router).

## Usage

As called from `terraform/modules/compute/main.tf`:

```hcl
module "gcp" {
  count                  = var.gcp_config == null ? 0 : 1
  source                 = "./gcp"
  config                 = var.gcp_config
  subnet_id              = var.gcp_subnet_id
  service_account_emails = var.gcp_service_accounts
  router_enabled         = var.gcp_router_enabled
  router_secret_id       = try(var.gcp_config.compute.bastion.auth_secret_id, null)
  network_cidr           = try(var.gcp_config.network.subnet.cidr, null)
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `config` | `object(...)` | yes | Shared configuration; this module selects its own settings. |
| `subnet_id` | `string` | yes | Subnetwork every VM is attached to. |
| `service_account_emails` | `map(string)` | yes | Service account emails keyed by VM resource key, for VMs that attach one. |
| `router_enabled` | `bool` | yes | Turn the bastion into a Tailscale subnet router for private intercloud traffic. |
| `router_secret_id` | `string` | no | Secret Manager secret ID (a name, not the value) holding the Tailscale auth key. |
| `network_cidr` | `string` | no | GCP subnet CIDR advertised by the router. |

## Outputs

| Name | Description |
|---|---|
| `public_ips` | Public IP addresses of instances with public access enabled |
| `private_ips` | Internal IPv4 addresses keyed by VM resource key. |
| `private_dns_names` | GCE internal DNS names keyed by VM resource key. |
| `instance_ids` | Terraform IDs of GCE instances keyed by VM resource key. |
| `numeric_instance_ids` | Numeric GCE instance IDs keyed by VM resource key, as used by Cloud Monitoring. |
| `data_disk_ids` | Persistent data disk IDs keyed by "<vm>/<disk>". |
| `bastion_private_ip` | Private IPv4 address of the GCP bastion/router, or null when it is not created. |
| `instance_links` | Self link, zone and private IP of each VM, keyed by VM resource key; used to build load balancer backends. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
