# database

Managed PostgreSQL. A cloud whose `database.provider` is a container on a VM gets `null`.

- `gcp/`: Cloud SQL with a private IP and IAM database users.
- `aws/`: RDS in the private subnets, master password managed by RDS.
- `azure/`: PostgreSQL Flexible Server with private access in its own peered VNet; the admin password goes to Key Vault.

Each child runs only when its input is not `null`.

## Inputs

| Name | Description |
|---|---|
| `gcp` | Cloud SQL settings, or null when GCP has no managed database. |
| `aws` | RDS settings, or null when AWS has no managed database. |
| `azure` | Azure PostgreSQL Flexible Server, or null. |

## Outputs

| Name | Description |
|---|---|
| `gcp_connection_name` | GCP: Cloud SQL instance connection name, or null. |
| `gcp_private_ip` | GCP: Cloud SQL private address, or null. |
| `aws_address` | AWS: RDS endpoint address, or null. |
| `aws_master_secret_arn` | AWS: ARN of the RDS-managed master password secret, or null. |
| `azure_fqdn` | Azure PostgreSQL private host name, or null. |
| `azure_admin_password_secret` | Key Vault secret with the Azure PostgreSQL admin password, or null. |
