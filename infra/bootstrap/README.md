# Bootstrap: GCP project and Terraform backend

`bootstrap.sh` prepares what Terraform needs before its first run: the project
and billing, the APIs, the `terraform-deployer` service account with its roles,
and the GCS state bucket. It reads `clouds.gcp.bootstrap` and the GCP settings
from `config.json`. Existing resources and the local key are reused, so it is
safe to run again.

Needs Bash, jq and gcloud, and an administrator account. From the repository root:

```bash
gcloud auth login
bash infra/bootstrap/bootstrap.sh
source infra/bootstrap/terraform.env.sh
terraform -chdir=infra init -backend-config=bootstrap/backend.hcl
```

- The service account key is written outside the repository, to
  `~/.config/datamonitor/keys/` (another folder: `DATAMONITOR_KEY_DIR`; a folder
  inside the repository is refused).
- `terraform.env.sh` (points Terraform at the key) and `backend.hcl` (bucket and
  prefix) are generated and gitignored.
- Bootstrap does not create VMs, Cloud SQL or private service access, and does
  not deploy the application: that is Terraform and Ansible.

The GCP and AWS states are already merged into this backend. Do not run
`init -migrate-state` from an old root: it does not merge states and can point
the backend at another one. To bring other existing resources under this state,
use an explicit `terraform import` and review the plan.
