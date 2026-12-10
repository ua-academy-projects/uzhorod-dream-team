# registry / azure

Basic container registry without the admin user; pulls use the VMs' identities (AcrPull from `modules/access/azure`).

Called through the `registry` dispatcher (`azure = {...}` or null); see `terraform/main.tf`.

## Inputs

| Name | Type | Description |
|---|---|---|
| `name` | `string` | Name prefix (letters and digits only). |
| `suffix` | `string` | Short stable suffix that makes the registry name unique. |
| `location` | `string` | Azure region. |
| `resource_group_name` | `string` | Resource group. |

## Outputs

| Name | Description |
|---|---|
| `id` | Container registry ID. |
| `login_server` | Registry host for image references. |
