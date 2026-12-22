# Deployment

Every command runs from the repository root through `make` (`make help` lists
them). Terraform builds the infrastructure, Ansible deploys the application;
no `make` target applies Terraform.

## Once per machine

```bash
gcloud auth login
gcloud auth application-default login
make setup            # Python environment, Ansible and its collections in .venv/
```

A new GCP project first needs [bootstrap](../infra/bootstrap/README.md). For
AWS install the AWS CLI and the Session Manager Plugin.

## Flow

1. **Configure.** Edit `config.json` and `monitoring.json`
   ([configuration](CONFIGURATION.md)); `make config-validate` checks them.
2. **Plan and apply the infrastructure.** `make tf-plan` validates the
   configuration and saves a plan to `/tmp/datamonitor.tfplan`. Review it and
   apply it yourself:
   `terraform -chdir=infra apply /tmp/datamonitor.tfplan`.
   See [infra/README.md](../infra/README.md).
3. **Resolve.** `make resolve` (run automatically by every Ansible target)
   applies the offline root `infra/resolve`: the same `modules/vm-config` that
   Terraform uses resolves profiles, names, zones, tags, disks, service accounts
   and firewall rules and writes them to `.deploy/resolved.json`. Ansible reads
   that file instead of deriving VMs again.
4. **Deploy.** `make configure` renders the dynamic inventory source
   (`.deploy/inventory.gcp.yaml`, generated: edit the configuration instead);
   `make deploy` builds or reuses the release, starts stopped VMs and runs every
   service playbook.

## GCP

```bash
make deploy        # validate/build the release, start VMs, deploy all services
make deploy-ui     # UI only
```

- **Releases.** Commit and push `DataFetcher/` first. A release is the last
  commit that changed `DataFetcher/`; its manifest in `.deploy/releases/` pins
  image digests, so repeated deployments reuse it. An older manifest can be
  passed for a rollback.
- **Start.** `start.yaml` checks that every configured VM exists and is in a
  stable state, then starts only the stopped ones; the inventory selects running
  VMs.
- **Connection.** Ansible reaches the bastion through IAP with OS Login (no key in
  its metadata) and the other VMs through the bastion (`ProxyCommand`) with the
  operator key from their `ssh-keys` metadata, which Terraform leaves alone.
- **Secrets.** Each VM reads its own `.env` from Secret Manager during the
  deployment. Ansible replaces only the host and port of the RabbitMQ/Redis URLs
  with the configured endpoints, in memory, and writes a root-owned `0600` file.
  Values may be quoted (`POSTGRES_PASSWORD="..."`); like Docker Compose, the K3s
  path strips one pair of outer quotes, so avoid values that themselves start and
  end with a quote.
- **Services.** Fetcher and History share the `http_service` role; UI keeps its
  HTTPS lifecycle, PostgreSQL its own render/stop/start steps.

### Cloud SQL

Review Cloud SQL plans while the instance runs (activation policy `ALWAYS`). With
the pinned Google provider a stopped instance makes the existing `history`
database look absent, and the plan proposes to create it. Terraform wants
`ALWAYS`, so an intentional stop (`NEVER`) always shows as a change; stopping
does not require removing anything from Terraform.

## Kubernetes

`kubernetes.engine` in `config.json` chooses K3s on GCP VMs or a managed cluster
(GKE, AKS, EKS). The same targets work for both:

```bash
make k3s              # K3s only: install/upgrade K3s (join token from Secret Manager)
make traefik          # the Ingress controller (K3s: check the bundled one; managed: pinned chart)
make deploy-k8s       # deploy the release to the kubernetes.namespace (K3s or GKE)
```

kubectl and helm run on one host: the first K3s server, or for a managed cluster
the bastion of its cloud (the API has no public address). `playbooks/cluster-client.yaml`
picks it; the role `kube_client` installs pinned kubectl and helm there (checksums
verified) and writes a kubeconfig made on your machine with your own login: GKE a
one-hour `gcloud auth print-access-token`, AKS `az aks get-credentials --admin`,
EKS a 15-minute `aws eks get-token` (made again on every run).
Nothing long-lived is stored on the bastion, and nothing changes on K3s.

### Managed cluster

```bash
make tf-plan TF_ARGS='-var azure_admin_cidrs=["<your-ip>/32"]'   # review: cluster, pools, identities, alerts
```

- **GKE**: zonal, private nodes and endpoint (the subnet, i.e. the bastion, is the
  only authorized network), Dataplane V2, Workload Identity. The application's
  pods and External Secrets act as `<name>-workload`, which holds the
  `node_access` permissions and secrets. Nodes run as `<name>-gke-node`.
  GKE's own pods (Dataplane V2, DNS, logging, metadata server) request about
  700m of the 940m CPU an `e2-medium` offers, so plan at least three medium nodes
  (the example: one system, two workers) or larger sizes. A control-plane /28
  (`kubernetes.managed.control_plane_cidr`) is required and must be free.
- **AKS**: private API with a public name (`private_cluster_public_fqdn_enabled`,
  no private DNS zone to manage), Azure CNI overlay with Cilium, user-assigned
  identities (control plane; kubelet with `AcrPull`), Container Insights into the
  `<name>-aks-logs` workspace. The Azure free trial has 4 vCPUs per region and
  deallocated VMs still count: the bastion (2) plus one 2-vCPU node fill it, so
  `azure-fetcher` has to go while AKS runs. `medium` on Azure is `Standard_D2s_v5`:
  AKS advises against burstable B-series for the system pool, and B-series
  capacity in `swedencentral` ran out during the test (`AllocationFailed`).
  Changes need an Azure login with MFA.
- **EKS**: private endpoint, Container Insights add-on, access entries (the AWS
  login that ran Terraform is the cluster admin). It needs private subnets in two
  availability zones. Ansible reaches it from the AWS bastion through Session
  Manager, so start that bastion first (`make start-aws`). An AWS account on the
  Free plan launches only Free Tier types (`t3.medium` is refused, the node group
  hangs in `CREATING`), so `medium` on AWS is `c7i-flex.large` (2 vCPU, 4 GiB).
- The application itself (`deploy-k8s`) runs on K3s or GKE: its images, secrets
  and Cloud SQL are in GCP. On AKS and EKS `make traefik` installs the Ingress
  controller only.

### K3s

`kubernetes.k3s.servers.count` servers (`k3s_servers`, embedded etcd,
control-plane taint) and `workers.count` workers (`k3s_workers`) are generated
VMs; the bastion stays the only entry point.

- **API load balancer.** `kubernetes.k3s.api_load_balancer` puts an
  internal TCP load balancer at `10.10.0.30:6443` in front of the servers.
  Workers, the bastion and `kubectl` use it; servers join the first server
  directly, because a passthrough load balancer answers a backend's own requests
  locally.
- **Join token.** Terraform creates the empty secret `datamonitor-k3s-token`;
  the first `make k3s` stores the cluster's token there and later runs read it.
  The value never enters the Terraform state, and nodes cannot read it.
- **Node identity.** Every node runs as `datamonitor-k3s-node`: Cloud SQL
  client, Artifact Registry reader and read access to the service secrets.
- **Images.** Nodes pull with their own service account through the kubelet
  credential provider `auth-provider-gcp` (built once from a pinned commit into
  `.deploy/bin/`), so there is no pull secret to refresh.
- **Secrets.** The External Secrets Operator is installed by the K3s Helm
  controller (a `HelmChart` resource; on GKE by helm), chart version pinned in
  `kubernetes.addons.external_secrets`.
  A `ClusterSecretStore` reads Secret Manager as the node service account, and one
  `ExternalSecret` per service turns its `.env` into `<service>-env` and re-syncs
  it every hour. Workloads restart only when a secret really changed.

## AWS

```bash
make deploy-aws       # build the AWS release, start the VMs, discover them, deploy
make inventory-aws    # list the discovered hosts
```

`deploy-aws` runs `build-aws`, `start-aws` and `configure-aws`, then the service
playbooks over the `amazon.aws.aws_ec2` inventory and the SSM connection. It
needs:

- `clouds.aws.account_id` (the provider refuses any other account) and an
  existing private `clouds.aws.ansible.ssm.bucket_name` with versioning
  disabled (suspended is not enough); transfers request AES256 encryption;
- controller credentials that can push to ECR and use the bucket, including
  `s3:GetBucketVersioning`;
- an AMI with the SSM Agent; Terraform attaches the SSM/ECR/Secrets Manager
  instance profile;
- each service's environment as a SecretString at
  `<clouds.aws.name>/<service>/env`. The VM fetches it itself, so the value
  never passes through the S3 transfer bucket.

The AWS path supports the container database; RDS routing and domain TLS are
not wired into the playbooks. Do not run the GCP deployment for an AWS-only or
mixed topology.

## Runbooks

Maintenance playbooks in `ansible/playbooks/runbooks/`, run against the GCP
inventory:

```bash
make runbook RUNBOOK=os-update                    # bastion and Compose VMs, one at a time; reboot only when required
make runbook RUNBOOK=k3s-os-update                # K3s nodes, workers first: drain, upgrade, reboot, wait Ready, uncordon
make runbook RUNBOOK=fail2ban-unban ARGS='-e ip=203.0.113.7'
```

`ARGS` passes extra `ansible-playbook` flags, e.g. `ARGS='--limit ui --check --diff'`.
