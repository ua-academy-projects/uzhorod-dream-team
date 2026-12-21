# `modules/k3s-node-identity`

One narrow service account for every K3s node. K3s has no Workload Identity, so pods use this node identity for Cloud SQL, Artifact Registry and their Secret Manager environments.

## Usage

As called from `infra/main.tf`:

```hcl
module "k3s_node_identity" {
  count  = local.k3s_node_identity ? 1 : 0
  source = "./modules/k3s-node-identity"

  project_id      = local.infrastructure.clouds.gcp.project_id
  account_id      = local.k3s_node_identity_config.account_id
  token_secret_id = local.k3s_node_identity_config.token_secret_id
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
| `account_id` | `string` | yes | Account ID of the service account attached to every K3s node (`kubernetes.k3s.node_account_id`). |
| `token_secret_id` | `string` | yes | Empty Secret Manager secret that Ansible fills with the K3s join token (`kubernetes.k3s.token_secret_id`). |
| `secret_ids` | `set(string)` | yes | Secret Manager secret IDs the application pods may read through the node identity. |
| `repository` | `object(...)` | yes | Artifact Registry repository the nodes pull application images from. |
| `permissions` | `set(string)` | yes | Permission words: `read_images` (repository reader), `connect_database`, `write_logs`, `write_metrics` (project roles). |

## Outputs

| Name | Description |
|---|---|
| `email` | Email of the service account attached to K3s nodes. |

Used from the root module in `infra/main.tf`; all settings come from `config.json`.
