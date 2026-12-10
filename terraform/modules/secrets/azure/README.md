# secrets / azure

Key Vault in RBAC mode. The operator running Terraform gets Key Vault Secrets Officer; secret values are written by the operator or Ansible, not kept in Terraform (except the generated database password).

Called through the `secrets` dispatcher (`azure = {...}` or null); see `terraform/main.tf`.

## Inputs

| Name | Type | Description |
|---|---|---|
| `name` | `string` | Name prefix. |
| `suffix` | `string` | Short stable suffix that makes global names unique. |
| `location` | `string` | Azure region. |
| `resource_group_name` | `string` | Resource group. |

## Outputs

| Name | Description |
|---|---|
| `vault_id` | Key Vault resource ID. |
| `vault_uri` | Key Vault URI. |
| `operator_access_id` | Role assignment that lets the operator write secrets; depend on it before writing. |
