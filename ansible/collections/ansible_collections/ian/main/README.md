# ian.main

A collection for deploying Kubernetes (k3s on VMs, or a managed cluster) on the project infrastructure (created by Terraform in the repository root).
How to run it: `ansible/README.md`.

## Structure

| Directory | Contents |
|---|---|
| `roles/` | `common`, `bastion` (Tailscale), `k3s`, `monitoring` on the VMs; `platform` (contents of the cluster) on localhost |
| `plugins/inventory/` | `multicloud`: the running VMs of both clouds and the ssh path through their bastions |
| `plugins/lookup/` | `osm_config` (reads `config.json`), `tf_output` (reads Terraform outputs) |
| `plugins/plugin_utils/` | shared helpers of those plugins |
| `playbooks/` | `site`, `assert_project` |
