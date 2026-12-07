# k3s on GCP

HA k3s cluster for the `osm` apps: 3 control planes (embedded etcd) and 3 workers on private VMs.

- **Terraform/OpenTofu** builds the infrastructure: VPC, NAT, VMs, load balancers, Cloud SQL, Secret Manager, Cloudflare DNS, Tailscale and monitoring.
- **Ansible** sets up k3s, Traefik, cert-manager, External Secrets and the apps.
- **`config.json`** is the single source of truth for both.

```
internet ──> external LB (80/443, source_ranges) ──> Traefik (DaemonSet on workers) ──> osm apps ──> Cloud SQL, Secret Manager
you ──> Tailscale ──> bastion (subnet router) ──> VMs, internal LB 10.10.0.100:6443 (k8s API)
```

Only the bastion has a public IP. Images come from Artifact Registry through the node identity (kubelet credential provider, no pull secrets).

## Requirements

| What | Notes |
|---|---|
| OpenTofu >= 1.8 | backend uses variables, Terraform cannot |
| gcloud, jq, kubectl | |
| ansible-core >= 2.18 | plus `google-auth` and `requests` importable by its Python |
| Tailscale client | on your machine |
| GCP | owner of the project, or a billing account for a new one |
| Cloudflare API token | `Zone.DNS: Edit` on `dns.zone` |
| Tailscale OAuth client | scopes `auth_keys` and `policy_file` (write), tag `tag:router` |
| ssh key | private key next to `ssh.public_key` |

## Configure

`config.json`, the keys to change for a new deployment:

| Key | Meaning |
|---|---|
| `providers.gcp.project_id`, `region`, `zones` | where everything is created |
| `storage.bucket` | bucket for the state (`state_prefix/`) and artifacts (`artifacts_prefix/`) |
| `dns.zone`, `dns.domains` | Cloudflare zone and the records pointing at the external LB |
| `tls.issuer`, `tls.email` | Let's Encrypt `staging` or `prod`, ACME account email |
| `ssh.public_key`, `ssh.bastion_from` | key for the VMs; who may ssh to the bastion (`MY_IP` = your current IP) |
| `load_balancer.external.source_ranges` | who may reach 80/443 (`MY_IP` or CIDRs) |
| `managed_db` | Cloud SQL Postgres: `enabled`, `size`, `disk_size_gb`, `deletion_protection` |
| `monitoring.notification_emails`, `monitoring.alerts` | alert recipients, nginx 5xx share and Cloud SQL disk thresholds |
| `instances` | VMs: role, zone, size |

Secrets for OpenTofu: `cp terraform.tfvars.example terraform.tfvars` and fill in the Cloudflare token and the Tailscale OAuth client.

## Deploy

```bash
# 1. Log in (the bootstrap and ansible inventory use these)
gcloud auth login
gcloud auth application-default login

# 2. Project, billing, APIs, bucket, the terraform@ service account; writes terraform.env.
#    For a new project or one without billing: cp bootstrap/bootstrap.env.example bootstrap/bootstrap.env and fill it in.
bootstrap/bootstrap.sh

# 3. Kubelet credential provider, downloaded by every node
gcloud storage cp bins/auth-provider-gcp gs://<bucket>/artifacts/

tofu init
tofu apply

# 5. Cluster
cd ansible
ansible-galaxy collection install -p collections google.cloud amazon.aws ansible.posix kubernetes.core
ssh-add ~/.ssh/id_ed25519
ansible-playbook ian.main.site

# 6. Access through Tailscale; the kubeconfig is written to k3s.kubeconfig (~/.kube/k3s-gcp.yaml)
sudo tailscale up --accept-routes
export KUBECONFIG=~/.kube/k3s-gcp.yaml
kubectl get nodes
```

Then confirm the email Google Cloud Monitoring sends to every `notification_emails` address.

## Check

```bash
kubectl get nodes -o wide              # 6 nodes Ready
kubectl -n osm get pods                # apps Running
kubectl get clustersecretstore,externalsecret -A   # secrets synced from Secret Manager
kubectl get certificate -A             # READY True
curl -I https://<domain>               # from an address in source_ranges
```

## Day 2

| Task | Do |
|---|---|
| Your public IP changed (`MY_IP`) | `tofu apply` |
| Add or resize a node | edit `instances`, `tofu apply`, `ansible-playbook ian.main.site` |
| Update `auth-provider-gcp` | upload it again (step 3), `ansible-playbook ian.main.site --tags k3s` |
| Chart versions or values (`k3s.helm_charts`) | `ansible-playbook ian.main.site --tags helm` |
| Manifests (`manifests/`) | `ansible-playbook ian.main.site --tags manifests` |
| Switch staging / prod certificate | `tls.issuer`, then `--tags manifests` |
| Ops Agent config | `--tags monitoring` |
| Lost kubeconfig | `--tags kubeconfig` |

More on Ansible, Tailscale and the inventory: [ansible/README.md](ansible/README.md).

## Teardown

```bash
source terraform.env
tofu destroy
```

With `managed_db.deletion_protection: true` set it to `false` and `tofu apply` first. The bucket and the `terraform@` service account
are bootstrap resources and stay.

## Layout

| Path | What |
|---|---|
| `config.json` | everything configurable |
| `bootstrap/` | one-time setup before OpenTofu |
| `main.tf`, `outputs.tf`, `backend.tf` | root module: reads `config.json`, calls the modules, checks the config |
| `modules/` | `network`, `routes`, `firewall`, `iam`, `instances`, `bastion`, `loadbalancing`, `database`, `secrets`, `dns`, `tailscale`, `monitoring`; each with `gcp/` and `aws/` where relevant |
| `ssh.tf`, `templates/` | generated `ssh_config` (ProxyJump through the bastion) |
| `manifests/` | Kubernetes manifests applied by Ansible (Jinja templates) |
| `ansible/` | inventory and the `ian.main` collection (roles `common`, `bastion`, `k3s`, `monitoring`) |
| `bins/` | `auth-provider-gcp` binary for the bucket |

## AWS

With `"default_provider": "aws"` the cluster is built in AWS instead: VPC, NAT gateway, NLBs, RDS and Secrets Manager.
`bootstrap/bootstrap.sh` then also creates the IAM role that OpenTofu assumes; the state stays in GCS. Only the GCP path is in use and
tested; image pulls from Artifact Registry rely on GCP node identities.
