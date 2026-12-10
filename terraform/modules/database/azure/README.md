# database / azure

PostgreSQL Flexible Server with private access only, in its own small network in `region` (which may differ from the VMs: a trial subscription gets PostgreSQL only in some regions). That network is peered with the VM network both ways and both are linked to the private DNS zone. Creates the application database and stores the generated admin password in Key Vault. `size` maps micro/small/medium to B_Standard_B1ms / B_Standard_B2s / GP_Standard_D2ds_v5.

Called through the `database` dispatcher (`azure = {...}` or null); see `terraform/main.tf`.

## Inputs

| Name | Type | Description |
|---|---|---|
| `name` | `string` | Name prefix. |
| `suffix` | `string` | Short stable suffix that makes the server name unique. |
| `location` | `string` | Azure region. |
| `resource_group_name` | `string` | Resource group. |
| `vnet_id` | `string` | VM network ID: peered with the database network and linked to the private DNS zone. |
| `region` | `string` | Region of the server and its network (may differ from the VMs). |
| `cidr` | `string` | Address space of the database network, peered with the VM network. |
| `vnet_name` | `string` | VM network name (for the peering). |
| `database_name` | `string` | Application database. |
| `size` | `string` | Cloud-neutral size word: micro, small or medium. |
| `postgres_version` | `string` | PostgreSQL major version. |
| `storage_gb` | `number` | Storage in GiB (32 or more). |
| `key_vault_id` | `string` | Key Vault that receives the admin password. |
| `key_vault_writer` | `string` | Role assignment that lets Terraform write to the vault (ordering only). |
| `zone` | `string` | Availability zone (1, 2 or 3); null lets Azure choose. Change it when a zone has no capacity. |

## Outputs

| Name | Description |
|---|---|
| `fqdn` | Private host name of the server. |
| `admin_password_secret` | Key Vault secret that holds the admin password. |
