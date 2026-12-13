# `modules/vm-config`

Pure configuration module and the **only place VMs are resolved**. It needs no
provider and creates no resources. From `config.json` it computes:

- profile expansion (`profiles` + per-instance overrides);
- cloud, resource key, image, machine type, region/zone and disk defaults;
- the per-cloud views used by the compute modules (`gcp_instances`, `gcp_bastion`, `aws_instances`);
- K3s node membership and whether intercloud routing is active.

Two roots call it:

| Caller | Purpose |
|---|---|
| `infra/main.tf` | builds the infrastructure |
| `infra/resolve` | offline; writes the `ansible` output to `.deploy/resolved.json` (`make resolve`) |

So Terraform and Ansible always agree on VM names, tags, zones, disks and service accounts.

## Usage

```hcl
module "vm_config" {
  source        = "./modules/vm-config"
  configuration = local.configuration # jsondecode(file("config/config.json"))
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `configuration` | `any` | yes | Decoded `config.json`. |

## Outputs

| Name | Description |
|---|---|
| `declared_instances` | Instances with profiles expanded. |
| `instances` | Instances normalized with cloud defaults. |
| `active_vm_clouds` | Clouds holding at least one application VM. |
| `intercloud_enabled` | Intercloud routing enabled and more than one cloud used. |
| `k3s_node_keys` / `k3s_node_identity` | K3s nodes and whether they get the node service account. |
| `gcp_instances` / `gcp_bastion` / `aws_instances` | Inputs for the compute modules. |
| `service_names` | Per-service secret and GCP service account names (`gcp`, `aws`), shared with Ansible. |
| `fixed_ips` | Fixed private addresses per cloud (used by the tests). |
| `ansible` | The view consumed by the Ansible `config` role. |
