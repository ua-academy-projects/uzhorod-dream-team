# Kubernetes on GCP, AWS or Azure

A cluster for the `osm` apps, `kubernetes.engine` in `config.json`: `k3s`, an HA cluster of 3 control planes (embedded etcd) and 3 workers
on private VMs, or `managed`: GKE in GCP, AKS in Azure, EKS in AWS.

- **Terraform** builds the infrastructure: VPC, NAT, VMs, load balancers, database, Cloudflare DNS, Tailscale and monitoring.
  One state for everything, the secrets too (GCP Secret Manager, for a cluster in any cloud) and the access of the cluster to them.
  The Workload Identity pool is made by Terraform too, the OIDC provider of the cluster in it by Ansible (managed: by Terraform).
- **Ansible** sets up Tailscale on the bastion and k3s on the VMs; then, from your machine and for both engines, Traefik, cert-manager,
  External Secrets and the apps.
- **`config.json`** is the single source of truth for both.

```
internet ──> external LB (80/443, source_ranges) ──> Traefik (DaemonSet) ──> osm apps ──> database; secrets from GCP Secret Manager
you ──> Tailscale ──> bastion (subnet router) ──> private k8s API   k3s: internal LB 10.10.0.100:6443, also the VMs
                                                                    managed: private endpoint of GKE, AKS or EKS, port 443
```

| | `k3s` | `managed` (GKE, AKS, EKS) |
|---|---|---|
| Nodes | VMs of `instances`, installed by Ansible, never upgraded by it | `kubernetes.managed.node_pools`; GKE and AKS upgrade them in the maintenance window, EKS does not |
| External LB | Terraform | the cloud (EKS: the AWS Load Balancer Controller, installed by Ansible), for the Service of Traefik, on a static IP of Terraform |
| Traefik | a chart of `kubernetes.helm_charts`, behind ServiceLB of k3s | the same chart, behind that load balancer |
| Workload Identity provider | Ansible, with the public keys of the cluster | Terraform, GCP reads the keys at the public issuer of the cluster |
| Clouds | GCP, AWS, Azure | GCP, Azure, AWS |

Only the bastion has a public IP. No service account key exists anywhere:

| What | How, the same in every cloud |
|---|---|
| Images (Artifact Registry) | pull secret `osm/gar-pull`, refreshed by External Secrets (ServiceAccount `osm/gar-puller`) |
| Secrets (Secret Manager) | External Secrets (ServiceAccount `external-secrets/gsm-reader`) |

GCP trusts those ServiceAccounts through Workload Identity Federation: it verifies their tokens with the public keys of the cluster
(k3s: Ansible uploads them; GKE, AKS and EKS: their issuer is public), so the API of the cluster stays private. In GCP too: the service account of a
node has no access to the secrets or the images, since on k3s every pod can take its token from the metadata server.

## Requirements

| What | Notes |
|---|---|
| Terraform >= 1.8 | |
| gcloud, jq, kubectl | `az` for Azure, `aws` for AWS; GKE: `gcloud components install gke-gcloud-auth-plugin`; AKS: `kubelogin` (`az aks install-cli`); EKS: `aws` v2 |
| helm, helm-diff >= 3.14.0 | both engines: Ansible installs the charts from your machine ([how](ansible/README.md#setup-one-time)) |
| ansible-core >= 2.18 | in a venv, with `ansible/requirements.txt` |
| Tailscale client | on your machine, both engines: the API of the cluster is private |
| GCP | owner of the project, or a billing account for a new one. Every cloud needs it |
| Images | the Artifact Registry repository `osm` in `providers.gcp.region` with `osm-fetcher`, `osm-frontend`, `osm-history` |
| Cloudflare API token | `Zone.DNS: Edit` on `dns.zone` |
| Tailscale OAuth client | scopes `auth_keys` and `policy_file` (write), tag `tag:router` |
| ssh key | private key next to `ssh.public_key` |

## Configure

`config.json`, the keys to change for a new deployment:

| Key | Meaning |
|---|---|
| `default_provider` | cloud of the cluster: `gcp`, `aws` or `azure` |
| `kubernetes.engine` | `k3s` or `managed` (with `default_provider: gcp`, `azure` or `aws`) |
| `kubernetes.kubeconfig` | where Ansible writes the kubeconfig on your machine |
| `kubernetes.pod_cidr`, `service_cidr` | ranges of the pods and the services, both engines; fixed once the cluster exists |
| `kubernetes.managed` | managed only: `version` (`auto`: the cloud upgrades), `maintenance_window` (`days`, `start_utc`, `duration_hours` from 4 to 24; `null`: whenever the cloud decides), `deletion_protection`, `node_pools` (name: up to 12 lowercase letters and digits; `size`, `zones`, `nodes_per_zone`, `disk_size_gb`, `disk_type`). GKE: `size` from `e2-standard-2` up, `disk_type` optional, else `defaults.disk_type`. AKS: a pool named `workers`, no B series, no `disk_type`, `days` one or all seven. EKS: `maintenance_window: null` (it has none), at least two zones in `providers.aws.zones`; `version: auto` is the latest version when the cluster is made, kept until the end of its standard support; `pod_cidr` does nothing (the pods take addresses of the private subnets). The control plane is regional |
| `iam.roles` | project roles of the VMs of `instances` only. The nodes of a managed cluster have their own account, made by Terraform |
| `providers.gcp.project_id`, `region`, `zones` | GCP project of the secrets, images and bucket; where a GCP cluster is created |
| `providers.azure.subscription_id` | subscription of an Azure cluster |
| `storage.bucket` | bucket for the state. The state bucket and prefix are also hardcoded in `backend.tf`: change both, then `terraform init -reconfigure` |
| `dns.zone`, `dns.domains` | Cloudflare zone and the records pointing at the external LB |
| `tls.issuer`, `tls.email` | Let's Encrypt `staging` or `prod`, ACME account email |
| `ssh.public_key`, `ssh.bastion_from` | key for the VMs; who may ssh to the bastion (`MY_IP` = your current IP) |
| `load_balancer.external.source_ranges` | who may reach 80/443 (`MY_IP` or CIDRs) |
| `managed_db` | Postgres: `enabled`, `cloud` (default `default_provider`; another cloud gets its network and bastion, the nodes reach the database through the bastions), `size`, `disk_size_gb`, `deletion_protection`; Azure: `private_ip` of the private endpoint (default host 200 of the private subnet) |
| `monitoring.notification_emails`, `monitoring.alerts` | alert recipients, nginx 5xx share and Cloud SQL disk thresholds |
| `instances` | k3s: the VMs of the nodes: role, zone, size. managed: `{}` |

Secrets for Terraform: `cp terraform.tfvars.example terraform.tfvars` and fill in the Cloudflare token and the Tailscale OAuth client.

## Deploy

From zero, in this order. Steps marked with a cloud are for a cluster there only.

```bash
# 1. Log in (the bootstrap, Terraform and the ansible inventory use these)
gcloud auth login
gcloud auth application-default login
#    Azure: az login (once per subscription: "AWS and Azure" below)          AWS: aws configure / aws sso login

# 2. Project, billing, APIs, bucket, the terraform@ service account and its roles; writes terraform.env.
#    For a new project or one without billing: cp bootstrap/bootstrap.env.example bootstrap/bootstrap.env and fill it in.
bootstrap/bootstrap.sh
source terraform.env          # in every terraform / ansible session (Ansible also takes OSM_GCP_ADMIN_SA from it)

# 3. Infrastructure, the secrets and the access of the cluster to them
terraform init
terraform apply

# 4. Ansible in its venv (once; then `. .venv/bin/activate` in every new shell; details: ansible/README.md)
cd ansible
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
ansible-galaxy collection install -r requirements.yml -p collections
pip install -r collections/ansible_collections/azure/azcollection/requirements.txt
ssh-add ~/.ssh/id_ed25519

# 5. The way to the private API of the cluster, then everything: k3s and its Workload Identity provider (not for managed), the
#    kubeconfig, External Secrets, the apps. helm and helm-diff: ansible/README.md, Setup
sudo tailscale up --accept-routes
ansible-playbook ian.main.site

# 6. The kubeconfig is written to kubernetes.kubeconfig
export KUBECONFIG=~/.kube/k3s-gcp.yaml        # the path of config.json
kubectl get nodes
```

The inventory needs the Python libraries of the clouds in use importable by Ansible's Python ([ansible/README.md](ansible/README.md)).
With monitoring (GCP), confirm the email Google Cloud Monitoring sends to every `notification_emails` address.

**Project IAM.** The default compute service account of the project is often an Editor, and an Editor can read and write the bucket:
the state, with the secrets in it. Nothing here uses that account. `bootstrap.sh` warns while the role is there; remove it:

```bash
gcloud projects remove-iam-policy-binding <project> \
  --member=serviceAccount:<project number>-compute@developer.gserviceaccount.com --role=roles/editor
```

## Limits

- **One cluster at a time.** The root module has one state and one cluster: an `apply` with another `default_provider` or
  `kubernetes.engine` destroys the previous cluster. Before leaving a managed cluster do step 1 of [Teardown](#teardown).
- **Managed is GKE, AKS or EKS.**
- **AKS has one administrator:** whoever runs `terraform apply`. Another user running it would take the role over.
- **EKS is administered by the role `<name>-terraform`** of `bootstrap.sh --aws`: run `terraform apply` after `source terraform.env`.
  Without `TF_VAR_aws_role_arn` your own AWS user becomes the administrator instead, and Ansible, which takes the role, gets
  `401 Unauthorized`.
- **The ingress of EKS is in one zone:** one Elastic IP, one NLB in the public subnet of the first zone (cross-zone to the pods). If
  that zone fails the site is down; the NAT gateway of AWS is one per VPC as well.
- **One database.** `db-url` holds its address (Cloud SQL, RDS or the private endpoint of Azure, in `managed_db.cloud`). With
  `managed_db.enabled: false` it is empty: `osm-history` stays in `CreateContainerConfigError`.
- **A database in another cloud** goes through two bastions: the private subnet of the cluster routes its range to the bastion of the
  cluster, Tailscale carries it to the bastion of the database, which source-NATs it into its VPC. Each bastion is a single point of
  failure for it, and the bandwidth is that of the tunnel. With `tailscale.manage_acl: false` add the grant from the VPC of the cluster
  to the database range (port 5432) to the policy by hand (`modules/tailscale`). The pods of GKE keep
  their own addresses on the way to private ranges and the tunnel only knows the VPC, so there the role `platform` installs
  `ip-masq-agent`: they leave with the address of their node. The VPC CNI of EKS does that by itself.
- **The networks must not overlap:** `providers.<cloud>.cidr` of the clouds in use, `managed_db.peering_cidr` (Cloud SQL) and the pods
  and services of the cluster (`kubernetes.pod_cidr`, `kubernetes.service_cidr`); `terraform plan` checks it.
- **The regional control plane of GKE is not free:** $0.10 an hour, and the free tier covers only zonal and Autopilot clusters
  ([pricing](https://cloud.google.com/kubernetes-engine/pricing)).

## Check

```bash
kubectl get nodes -o wide              # every node Ready
kubectl -n osm get pods                # apps Running
kubectl get clustersecretstore,externalsecret -A   # secrets synced from Secret Manager
kubectl get certificate -A             # READY True
curl -I https://<domain>               # from an address in source_ranges
```

## Checklist after a deploy

- [ ] `kubectl get clustersecretstore cloud-secrets` is Ready, `kubectl -n osm get externalsecret gar-pull` is `SecretSynced`.
- [ ] The `osm-*` pods start without `ImagePullBackOff` (a short one right after the first deploy, before the secret is there, is
      normal): `kubectl -n osm get pods`.
- [ ] The pull secret renews itself. After more than an hour (the life of a token) `.status.refreshTime` is recent and a new pull works:

      ```bash
      kubectl -n osm get externalsecret gar-pull -o jsonpath='{.status.refreshTime}{"\n"}'
      kubectl -n osm run pull-check --rm -i --restart=Never --image-pull-policy=Always \
        --image=<region>-docker.pkg.dev/<project>/osm/osm-frontend:v2.0 \
        --overrides='{"spec":{"imagePullSecrets":[{"name":"gar-pull"}]}}' -- true
      ```
- [ ] A second `ansible-playbook ian.main.site` reports `changed=0`.
- [ ] GCP: a pod cannot read a secret with the account of the node (it has no Secret Manager role):
      `kubectl run md --rm -i --restart=Never --image=curlimages/curl -- sh -c 'T=$(curl -s -H Metadata-Flavor:Google
      http://169.254.169.254/computeMetadata/v1/instance/service-accounts/default/token | sed "s/.*access_token\":\"\([^\"]*\).*/\1/");
      curl -s -H "Authorization: Bearer $T" https://secretmanager.googleapis.com/v1/projects/<project>/secrets/db-url/versions/latest:access'`
      answers `403 PERMISSION_DENIED`. The same on GKE, where the token is not even the one of the node (`GKE_METADATA`).
- [ ] managed: without Tailscale the API does not answer (`kubectl get nodes` times out).
- [ ] EKS: a pod does not reach the role of its node (IMDSv2, hop limit 1): no token comes back, the call times out:
      `kubectl run md --rm -i --restart=Never --image=curlimages/curl -- curl -s -m 5 -X PUT
      -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' http://169.254.169.254/latest/api/token`

When the trust fails (`kubectl -n osm describe externalsecret gar-pull`):

| Message | Check |
|---|---|
| `invalid_grant`, the signature cannot be verified | k3s: the cluster has new keys: `ansible-playbook ian.main.site --tags wif` |
| `invalid_target`, no such provider | the provider is missing. k3s: `--tags wif`; managed: `terraform apply`; `gcloud iam workload-identity-pools providers list --workload-identity-pool="$(terraform output -raw wif_pool)" --location=global` |
| `Permission denied` on the secret or the repository | `terraform apply` not done, the secret is not `cluster: true` in `config.json`, or the repository is not `osm` |

## Day 2

| Task | Do |
|---|---|
| Your public IP changed (`MY_IP`) | `terraform apply`; managed: then `--tags helm` (`loadBalancerSourceRanges` of Traefik) |
| Add or resize a node | k3s: edit `instances`, `terraform apply`, `ansible-playbook ian.main.site`; managed: edit `kubernetes.managed.node_pools`, `terraform apply` (look in the plan whether the pool is replaced) |
| Kubernetes version | managed: GKE and AKS upgrade by themselves (`version: auto`, in `maintenance_window`); EKS keeps its version until the end of its standard support, the image of its nodes changes only with a new node group; k3s: `kubernetes.k3s.version` is for new nodes only, upgrades are manual |
| Traefik | its entry in `kubernetes.helm_charts`, then `--tags helm`; the CRDs of the chart by hand ([ansible/README.md](ansible/README.md#contents-of-the-cluster)) |
| Chart versions or values (`kubernetes.helm_charts`) | `ansible-playbook ian.main.site --tags helm` |
| Platform (`roles/platform`: ClusterSecretStore, ClusterIssuers, `gar-pull`) | `ansible-playbook ian.main.site --tags platform` |
| The application (`charts/osm`; new images: `appVersion` in `Chart.yaml`) | `ansible-playbook ian.main.site --tags osm` |
| Switch staging / prod certificate | `tls.issuer`, then `--tags osm` |
| Ops Agent config | `--tags monitoring` |
| Lost kubeconfig | `--tags kubeconfig` |
| Another `managed_db.cloud` | a new empty database, nothing is copied: `terraform apply`, `ansible-playbook ian.main.site`, then the next row |
| New database or password on a running cluster | the secret is read once an hour and the pods do not read it again: `kubectl -n osm annotate externalsecret osm-history-db force-sync=$(date +%s) --overwrite`, then `kubectl -n osm rollout restart daemonset/osm-history` |
| Look into the database | over Tailscale: `PGPASSWORD="$(terraform output -raw managed_db_password)" psql "postgresql://history@$(terraform output -json managed_db \| jq -r .host):5432/history?sslmode=require"` |
| New or changed secret | `config.json` `secrets` (`cluster: true` when the cluster reads it), its value in `module "secrets"` of `main.tf` or by hand, `terraform apply`, then an `ExternalSecret` in `charts/osm` (or the platform) |
| Cluster rebuilt | `ansible-playbook ian.main.site`. k3s: its new keys go to the provider (`--tags wif` alone does that); managed: GCP reads them at the issuer |
| Another `kubernetes.engine` or `default_provider` | leaving a managed cluster: step 1 of [Teardown](#teardown) first. `terraform apply` makes a new Workload Identity pool and moves the access to it; right after it `ansible-playbook ian.main.site` (on a running cluster `--tags wif,platform` is enough): until then the cluster cannot read the secrets or renew `gar-pull` |
| Stop trusting the cluster | `gcloud iam workload-identity-pools providers update-oidc <name>-<cloud> --disabled --workload-identity-pool="$(terraform output -raw wif_pool)" --location=global` (`--no-disabled` brings it back; tokens already issued live on for up to an hour). Do not delete the provider: its id stays taken for about 30 days |
| The provider was deleted | a new pool: `terraform apply -replace=random_id.wif_pool`, then `ansible-playbook ian.main.site --tags wif,platform` (managed: `--tags platform`) |

More on Ansible, Tailscale and the inventory: [ansible/README.md](ansible/README.md).

## Teardown

```bash
source terraform.env
terraform destroy
```

A managed cluster, in this order: its load balancer is made by the cloud, not by Terraform, and GKE keeps the disks of the cluster.
Steps 1 and 3 also go before and after an `apply` that replaces the cluster (another `kubernetes.engine` or `default_provider`).

```bash
# 1. Over Tailscale: the Service of Traefik goes, and the cloud removes its load balancer and lets go of the static IP
export KUBECONFIG=~/.kube/osm-gcp.yaml        # kubernetes.kubeconfig
helm -n traefik uninstall traefik --wait
kubectl get svc -A | grep LoadBalancer        # nothing

# 2. With kubernetes.managed.deletion_protection: true set it to false and `terraform apply` first
source terraform.env
terraform destroy

# 3. GKE only: the disks of the PVCs (RabbitMQ) are left: look at the list, then delete those of this cluster. In AKS they are in the
#    resource group of the nodes (MC_...) and go with it: `az group list -o table` shows neither it nor <name>-rg
gcloud compute disks list --project=<project> --filter='name~^pvc-'
gcloud compute disks delete <disk> --zone=<zone> --project=<project>
```

EKS: step 1 needs the AWS Load Balancer Controller still running, only it deletes the NLB and lets go of the Elastic IP. Before step 2
also `helm -n osm uninstall osm` and `kubectl -n osm delete pvc --all`, or the EBS volume of RabbitMQ stays. Afterwards no NLB, Elastic
IP, EBS volume tagged `project=<name>`, security group `k8s-*` or detached network interface may be left in AWS: the last two keep the
VPC from being deleted. This order has not been run yet.

If it stops with `database "history" is being accessed by other users` (Cloud SQL), close your clients and run it again. If an earlier
`apply` was cut off, some resources may be in the cloud but not in the state: `terraform destroy` does not see them, compare with the
console. A route table of Azure that is `in use`: `az network vnet subnet update -g <name>-rg --vnet-name <name>-vpc -n private-subnet
--remove routeTable`.

With `managed_db.deletion_protection: true` set it to `false` and `terraform apply` first. The bucket and the `terraform@` service
account are bootstrap resources and stay. The secrets are deleted with the rest, and so is the Workload Identity pool with its
provider; the next `terraform apply` makes a pool with another id, since a deleted one keeps its id for about 30 days.

### The old pool `<name>-clusters`

Earlier versions of `bootstrap/bootstrap.sh` created the pool `<name>-clusters` (no suffix). Neither it nor the providers in it are
used any more. Remove it by hand, once; deleting the pool is enough, its providers stop working with it:

```bash
gcloud iam workload-identity-pools list --location=global --project=<project>
gcloud iam workload-identity-pools providers list --workload-identity-pool=<name>-clusters --location=global --project=<project>
gcloud iam workload-identity-pools delete <name>-clusters --location=global --project=<project>
```

## Layout

| Path | What |
|---|---|
| `config.json` | everything configurable |
| `bootstrap/` | one-time setup before Terraform |
| `main.tf`, `outputs.tf`, `backend.tf` | root module: reads `config.json`, calls the modules, checks the config; `backend.tf` holds the state bucket and prefix |
| `modules/` | `network`, `routes`, `firewall`, `iam`, `instances`, `bastion`, `loadbalancing`, `kubernetes`, `database`, `secrets`, `dns`, `tailscale`, `monitoring`; with `gcp/`, `aws/`, `azure/` where relevant |
| `ssh.tf`, `templates/` | generated `ssh_config` (ProxyJump through the bastion) |
| `charts/osm/` | Helm chart of the application (fetcher, frontend, history, RabbitMQ, Redis, their `ExternalSecret`s), installed by Ansible |
| `ansible/` | inventory and the `ian.main` collection (roles `common`, `bastion`, `k3s`, `monitoring`, `platform`) |

## AWS and Azure

With `"default_provider": "aws"` or `"azure"` the cluster is built there: network, NAT gateway, then VMs and load balancers (k3s), AKS or EKS.
The database is in `managed_db.cloud`: RDS or Azure Database for PostgreSQL. The state stays in GCS, the secrets in GCP Secret Manager, the images in Artifact Registry. For AWS
`bootstrap/bootstrap.sh --aws` also creates the IAM role that Terraform assumes (`TF_VAR_aws_role_arn` in `terraform.env`; EKS needs
it, see Limits); run it again after an update of the script, it adds what is new (`eks:*` for EKS). A role created by an earlier version still has a policy
for AWS Secrets Manager, which is no longer used:

```bash
aws iam detach-role-policy --role-name <name>-terraform --policy-arn arn:aws:iam::aws:policy/SecretsManagerReadWrite
```

For Azure `bootstrap/bootstrap.sh` (by itself when `config.json` has the cluster, a VM or the database there, otherwise with `--azure`)
registers the resource providers in `providers.azure.subscription_id`: azurerm registers none. Once per subscription, by hand:

- the role `Owner`: Terraform gives roles to AKS and to its administrator;
- quota for the family of the nodes (`large` = `Standard_D2as_v5`, DASv5): `az vm list-usage -l <region> -o table`.

A quota is not capacity: if the database fails with `RegionalAllocationFailed`, take another size in `providers.azure.db_sizes` (in
`southafricanorth` `B_Standard_B2ats_v2` was there when `B1ms` and `B2s` were not), another `managed_db.az` or another cloud.

## What has been tested

| Path | State |
|---|---|
| managed, GCP (GKE) | live: the whole playbook, the site over https, the database in GCP and in Azure, moving it back (2026-12-20) |
| managed, Azure (AKS) | live: the whole playbook, the site over https, the database in Azure and in GCP, `terraform destroy` (2026-12-20) |
| managed, AWS (EKS) | live: the whole playbook, the site over https, the database in AWS (RDS) and in GCP (2026-12-22); not yet: teardown, the EKS checks above |
| k3s, GCP | deployed and tested before the role `k3s` was split in `k3s` and `platform`; since then only `terraform plan`, `--syntax-check` and `ansible-lint` |
| k3s, AWS and Azure | not tested |
