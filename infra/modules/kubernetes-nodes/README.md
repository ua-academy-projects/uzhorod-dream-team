# `modules/kubernetes-nodes/gcp`

One narrow service account for every K3s node. K3s has no Workload Identity, so pods use this node identity for Cloud SQL, Artifact Registry and their Secret Manager environments.

## Usage

As called from `terraform/main.tf`:

```hcl
module "gcp_kubernetes_nodes" {
  count  = local.k3s_node_identity ? 1 : 0
  source = "./modules/kubernetes-nodes/gcp"

  project_id      = local.infrastructure.clouds.gcp.project_id
  account_id      = local.gcp_kubernetes.node_account_id
  token_secret_id = try(local.gcp_kubernetes.token_secret_id, "datamonitor-k3s-token")
  repository      = module.registry.gcp_repository
  permissions     = module.vm_config.k3s_node_access.permissions
  secret_ids = toset([
    for service in module.vm_config.k3s_node_access.secrets : module.secrets.gcp_env_secret_ids[service]
  ])
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `project_id` | `string` | yes | GCP project of the K3s node service account. |
| `account_id` | `string` | yes | Account ID of the service account attached to every K3s node. |
| `secret_ids` | `set(string)` | yes | Secret Manager secret IDs the application pods may read through the node identity. |
| `repository` | `object(...)` | yes | Artifact Registry repository the nodes pull application images from. |
| `permissions` | `set(string)` | yes | Permission words: `read_images` (repository reader), `connect_database`, `write_logs`, `write_metrics` (project roles). |

## Outputs

| Name | Description |
|---|---|
| `email` | Email of the service account attached to K3s nodes. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
