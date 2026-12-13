# access / azure

Role assignments for the VM identities: Key Vault Secrets User for every VM, AcrPull for VMs whose service has `read_images`.

Called through the `access` dispatcher (`azure = {...}` or null); see `terraform/main.tf`.

## Inputs

| Name | Type | Description |
|---|---|---|
| `principal_ids` | `map(string)` | Managed identity per VM (modules/compute/azure). |
| `secret_readers` | `set(string)` | VMs (resource keys) that read their service secret. |
| `image_readers` | `set(string)` | VMs (resource keys) with the read_images permission. |
| `key_vault_id` | `string` | Key Vault ID. |
| `registry_id` | `string` | Container registry ID. |
