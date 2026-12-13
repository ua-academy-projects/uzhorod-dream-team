# access

Who may reach what, as cloud permissions.

- `gcp/`: IAP tunnel to the bastion SSH port for the operators (`iap_members`).
- `aws/`: an IAM role and instance profile per VM: SSM, its own secret, its ECR repository.
- `azure/`: role assignments for the VM identities: Key Vault Secrets User, AcrPull for `read_images`.

Each child runs only when its input is not `null`.

## Inputs

| Name | Description |
|---|---|
| `gcp` | IAP tunnel access to the GCP bastion, or null. |
| `aws` | Instance profiles of the AWS VMs, or null. |
| `azure` | Azure role assignments for the VM identities, or null. |

## Outputs

| Name | Description |
|---|---|
| `aws_profiles` | AWS: instance profile name per service, or empty. |
