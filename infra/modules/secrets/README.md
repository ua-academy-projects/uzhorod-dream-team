# secrets

Per-service application secrets; only the containers, values are written outside Terraform.

- `gcp/`: a Secret Manager secret and a service account per service.
- `aws/`: a Secrets Manager secret per service, named by `vm-config` (`<name>/<service>/env`).
- `azure/`: a Key Vault (RBAC); the operator gets Secrets Officer.

Each child runs only when its input is not `null`.

## Inputs

| Name | Description |
|---|---|
| `gcp` | GCP Secret Manager settings, or null when GCP holds no application secrets. |
| `aws` | AWS Secrets Manager settings, or null when AWS holds no application secrets. |
| `azure` | Azure placement and naming, or null. |

## Outputs

| Name | Description |
|---|---|
| `gcp_service_account_emails` | GCP: service account email per service, or empty. |
| `gcp_env_secret_ids` | GCP: Secret Manager secret ID per service, or empty. |
| `aws_arns` | AWS: secret ARN per service, or empty. |
| `azure_vault_id` | Azure Key Vault ID, or null. |
| `azure_vault_uri` | Azure Key Vault URI, or null. |
| `azure_operator_access_id` | Operator write access to the vault (ordering for secret writes). |
