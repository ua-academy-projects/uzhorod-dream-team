# registry

Container registries for the application images.

- `gcp/`: one Artifact Registry repository.
- `aws/`: one ECR repository per service.
- `azure/`: Azure Container Registry (Basic, no admin user).

Each child runs only when its input is not `null`.

## Inputs

| Name | Description |
|---|---|
| `gcp` | Artifact Registry settings, or null. |
| `aws` | ECR settings, or null. |
| `azure` | Azure placement and naming, or null. |

## Outputs

| Name | Description |
|---|---|
| `gcp_url` | GCP: Artifact Registry repository URL, or null. |
| `gcp_repository` | GCP: repository location and name, or null. |
| `aws_arns` | AWS: ECR repository ARN per service, or empty. |
| `aws_urls` | AWS: ECR repository URL per service, or empty. |
| `azure_id` | Azure container registry ID, or null. |
| `azure_login_server` | Azure container registry host, or null. |
