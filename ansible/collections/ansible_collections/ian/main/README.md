# ian.main

A collection for deploying k3s on the project infrastructure (the VMs are created by OpenTofu in the repository root).
How to run it: `ansible/README.md`.

## Structure

| Directory | Contents |
|---|---|
| `roles/` | `common`, `bastion` (Tailscale), `k3s` |
| `plugins/inventory/` | `multicloud`: the running VMs of both clouds and the ssh path through their bastions |
| `plugins/lookup/` | `osm_config` (reads `config.json`), `tofu_output` (reads OpenTofu outputs) |
| `plugins/plugin_utils/` | shared helpers of those plugins |
| `playbooks/` | `site`, `assert_project` |
