# `modules/load-balancer/gcp`

Internal passthrough TCP load balancers with a fixed private address, e.g. one stable K3s API endpoint in front of the three servers. Backends are the VMs of an Ansible group; Google health-check ranges are allowed on the backend tag.

## Usage

As called from `terraform/main.tf`:

```hcl
module "gcp_load_balancers" {
  count  = length(local.gcp_load_balancers) > 0 ? 1 : 0
  source = "./modules/load-balancer/gcp"

  project_id     = local.infrastructure.clouds.gcp.project_id
  region         = local.infrastructure.clouds.gcp.region
  network_id     = module.network.gcp_network_id
  subnet_id      = module.network.gcp_subnet_id
  load_balancers = local.gcp_load_balancers
  instances = { for key, vm in module.compute.gcp_instance_links : key => merge(vm, {
    groups = local.gcp_instances[key].groups
    # The configured zone is known at plan time, which keeps the per-zone groups plannable.
    zone = coalesce(try(local.gcp_instances[key].zone, null), vm.zone)
  }) if contains(keys(local.gcp_instances), key) }
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `project_id` | `string` | yes | GCP project that owns the load balancers. |
| `region` | `string` | yes | Region of the internal load balancers; must match the subnet region. |
| `network_id` | `string` | yes | VPC network ID the forwarding rules and health-check firewall belong to. |
| `subnet_id` | `string` | yes | Subnetwork the internal frontend addresses are reserved in. |
| `load_balancers` | `map(object(...))` | no | Internal TCP load balancers keyed by name: fixed private address, TCP port, the Ansible group whose VMs are backends and the network tag those backends carry. |
| `instances` | `map(object(...))` | yes | Candidate backend VMs keyed by resource key, with their self link, zone, private IP and Ansible groups. |

## Outputs

| Name | Description |
|---|---|
| `addresses` | Private frontend IPv4 address of each internal load balancer, keyed by name. |
| `backend_instances` | Backend VM resource keys of each internal load balancer, keyed by name. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
