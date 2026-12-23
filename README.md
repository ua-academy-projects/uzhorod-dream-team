# ISS position tracker on Kubernetes across clouds

The app shows where the International Space Station is now, where it has been and when it passes over a chosen place. It runs in one Kubernetes cluster, managed (AKS, GKE or EKS) or k3s on VMs, with Cloud SQL for PostgreSQL in GCP. One file, `config.json`, picks the cluster and its cloud; Terraform builds the infrastructure and Ansible deploys the app.

| Component | What it does |
|---|---|
| `fetcher` (Go) | polls the ISS API and publishes positions to the queue |
| `history` (Go) | stores positions in Postgres; serves history, settings and pass predictions |
| `ui` (Vue 3, nginx) | the site; proxies the API to `history` over TLS |
| `cloudflared` | Cloudflare Tunnel, the only way in from the internet by default |
| `certbot` | the Let's Encrypt certificate of the site |

| Cluster | `kubernetes` in `config.json` | Nodes |
|---|---|---|
| AKS | `type: managed`, `cloud: azure` | node pool in Azure |
| GKE | `type: managed`, `cloud: gcp` | node pool in GCP |
| EKS | `type: managed`, `cloud: aws` | managed node group in AWS |
| k3s | `type: k3s` | three or more Ubuntu 26.04 servers with embedded etcd and optional agents from `vms`, each in GCP, Azure or AWS |

Every cloud that is used has a bastion `<prefix>-<cloud>-jump` (`clouds.<cloud>.bastion`), the only VM with a public IP. It is a Tailscale subnet router for its cloud and, with `ssh: true`, also an SSH jump host. Your machine and the clouds are connected through your tailnet: Terraform needs only the cloud APIs, while Ansible, kubectl and Headlamp reach the private addresses directly, and the cluster reaches Cloud SQL in GCP over the same routers. SSH through a bastion is only the fallback.

Settings live in `config.json`. Secrets live in Google Secret Manager, the Tailscale auth key also in Azure Key Vault and AWS SSM where a bastion of that cloud reads it. Run every command from the repository root in Linux or WSL.

| Path | Content |
|---|---|
| `config.example.json`, `config.schema.json` | configuration template and its JSON Schema |
| `infra/` | Terraform: one module per role (`network`, `firewall`, `bastion`, `vm`, `identity`, `kubernetes`, `monitoring`) with one child per cloud, and the GCP-only `cloudsql`, `iam`, `registry`, `registry_access`, `workload_identity`, `public_lb`; `layout` resolves `config.json` and checks it, `cloud-init` renders the first-boot configuration |
| `ansible/` | collections `iss.platform` (generic roles, inventory from `config.json`) and `iss.tracker` (project roles, the Helm chart), playbooks and runbooks |
| `services/` | sources and Dockerfiles of the images |
| `scripts/` | bootstrap, secrets, key rotation, API tunnel, read-only kubeconfig |
| `docs/monitoring.md` | metrics, alerts and dashboards |

## 1. Tools (once per machine)

```bash
sudo apt-get update && sudo apt-get install -y apt-transport-https ca-certificates gnupg curl jq openssl
curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg | sudo gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg
echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" | sudo tee /etc/apt/sources.list.d/google-cloud-sdk.list
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install -y google-cloud-cli terraform python3-venv rsync shellcheck
```

direnv loads the project environment whenever you `cd` into the repository: `sudo apt-get install -y direnv`, add `eval "$(direnv hook bash)"` to `~/.bashrc`, then once in the repository `direnv allow` (again after `.envrc` changes). `.envrc` creates the Ansible venv in `~/.cache/iss-ansible` (and refreshes it when `ansible/requirements.*` change), checks `config.json` against `config.schema.json` (errors are shown, the environment still loads), exports the `terraform@` key for Terraform, its state backend, `gcloud` and Ansible (`GOOGLE_APPLICATION_CREDENTIALS`, `CLOUDSDK_AUTH_CREDENTIAL_FILE_OVERRIDE`, `GCP_SERVICE_ACCOUNT_FILE`), the state bucket for `terraform init` (`TF_CLI_ARGS_init`) and `ANSIBLE_CONFIG` (Ansible ignores `ansible.cfg` in the world-writable `/mnt/c`). So inside the repository `gcloud` runs as `terraform@`; `bootstrap.sh`, `secret-set.sh`, `tailscale-key-set.sh` and `sa-key-rotate.sh` drop that and run as you. Run Terraform as `terraform -chdir=infra <cmd>` and Ansible as `ansible-playbook ansible/playbooks/<playbook>` from the repository root.

Docker: Docker Desktop → Settings → Resources → WSL integration → enable the WSL distro. Check with `docker version`.

Azure: `curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash`, then `az login`. Terraform's `azurerm` and `azuread` providers use that login and need it on every run, also when nothing lives in Azure (they ask for a token while planning). AWS only when a VM or the cluster lives there: AWS CLI v2 with a profile named in `clouds.aws.profile`.

Tailscale, logged in to your tailnet and accepting subnet routes: with WSL, Tailscale for Windows with "Use Tailscale subnets" on (WSL traffic leaves through Windows); on Linux `tailscale up --accept-routes`.

## 2. SSH key (once per machine)

```bash
ssh-keygen -t ed25519 -N '' -C iss-gcp -f ~/.ssh/iss_gcp_ed25519
install -d -m 700 ~/.ssh/iss_gcp
if ! grep -qxF 'Include iss_gcp/*.conf' ~/.ssh/config 2>/dev/null; then printf 'Include iss_gcp/*.conf\n\n%s\n' "$(cat ~/.ssh/config 2>/dev/null)" > ~/.ssh/config.new && mv ~/.ssh/config.new ~/.ssh/config && chmod 600 ~/.ssh/config; fi
gcloud auth login
```

## 3. Configuration

```bash
cp config.example.json config.json
```

The example is a managed AKS cluster in Azure (`provider: azure`, `vms: {}`, `kubernetes.type: managed`, `clouds.azure.apiserver_subnet_cidr`) with Cloud SQL and bastions in Azure and GCP; see "Kubernetes flavor" below. For k3s instead set `"provider": "gcp"`, `"kubernetes": {"type": "k3s"}` and the nodes in `vms`, for example:

```json
"vms": {
  "k3s1": {"ip": "10.10.0.10", "machine_type": "medium", "disk_gb": 20, "disk_type": "fast"},
  "k3s2": {"ip": "10.10.0.11", "machine_type": "medium", "disk_gb": 20, "disk_type": "fast"},
  "k3s3": {"ip": "10.10.0.12", "machine_type": "medium", "disk_gb": 20, "disk_type": "fast"},
  "agent1": {"ip": "10.10.0.20", "role": "agent", "machine_type": "medium", "disk_gb": 20, "disk_type": "fast"}
}
```

`config.schema.json` describes every setting; every script, Terraform and Ansible check `config.json` against it first. The main parts:

- `provider`: default cloud of every VM; `vms.<key>.cloud` puts one VM elsewhere. Moving a VM to another cloud changes `cloud` and `ip` together (the IP must lie in that cloud's subnet): `terraform -chdir=infra apply` recreates it there with an empty disk, `ansible-playbook ansible/playbooks/k3s.yml` joins it again.
- `project.region`/`zone`: common names (`frankfurt`, `a`); each cloud maps them in `clouds.<cloud>.region.<name>` to its own region and full zone; `clouds.<cloud>.place` overrides them for one cloud.
- `clouds.<cloud>`: catalogs (`machine_type`, `image`, `disk_type`: common name → value of that cloud), networks (`gcp`: `subnet_cidr`, `psa_cidr`; `azure`: `subscription_id`, `tenant_id`, `vnet_cidr`, `subnet_cidr`; `aws`: `profile`, `vpc_cidr`, `subnet_cidr`, `public_subnet_cidr`) and `bastion` (`ip`, `ssh`, optional sizes). Every cloud with VMs needs a bastion; every bastion is a Tailscale subnet router, `ssh: true` also opens the SSH fallback. Networks must not overlap each other or `100.64.0.0/10`.
- `tailscale`: `tag` of the routers, `udp_port`, and where each cloud keeps the auth key (`gcp_secret`, `azure_secret`, `aws_parameter`); no secret values.
- `vms`: servers (`role: server`, default) and agents (`role: agent`), each with `ip` and sizes; an odd number of servers, at least 3; less than 2 GB is refused. The k3s nodes above use `medium` (GCP `e2-medium`, Azure `Standard_D2als_v6`, AWS `c7i-flex.large`, 2 vCPU, 4 GB) with disk `fast` (GCP `pd-balanced`, Azure `Premium_LRS`, AWS `gp3`); the bastions stay on `micro` with `standard` disks. GCP N4/C4 machines take only `hyperdisk-*` disks and E2 only `pd-*`; Terraform refuses a mismatch.
- The rest (`access`, `domain`, `tls`, `app`, `postgres`, `registry`, `images`, `cert_manager`, `public`, `cloudsql`, `monitoring`) is described in the schema; `public.enabled` needs an agent in GCP; `monitoring.ops_agent` covers GCP VMs, `monitoring.cluster` a managed cluster in its own cloud.

Azure image references are `publisher:offer:sku:version` (example `Canonical:ubuntu-26_04-lts:server:latest`; `az vm image list --publisher Canonical --all -o table` shows what exists in your region).

etcd wants low latency between servers: keep the servers in one cloud and region and put only agents elsewhere unless you accept slower writes (each write waits for a quorum round trip).

## 4. Bootstrap (once per project)

```bash
./scripts/bootstrap.sh
./scripts/secret-set.sh CF_TUNNEL_TOKEN
./scripts/secret-set.sh CLOUDFLARE_API_TOKEN
```

Creates or reuses the GCP project (also with VMs in other clouds: the state bucket, Secret Manager, Artifact Registry and Cloud SQL live there), enables the APIs (including the Security Token Service), creates the `terraform` service account with its key at `access.sa_key_file` and the secrets (the Tailscale secret empty). Nothing in Azure or AWS: Terraform uses your `az login` and the AWS profile.

## 5. Infrastructure and Tailscale

```bash
terraform -chdir=infra init
terraform -chdir=infra apply
```

Then, once per tailnet, in the Tailscale admin console:

1. Access controls: the tag, route approval and access for yourself, with your subnets and tag:

   Port `2222` stands for your `access.ssh_port`.

   ```json
   {
     "tagOwners": {"tag:iss-router": ["autogroup:admin"]},
     "autoApprovers": {"routes": {"10.10.0.0/24": ["tag:iss-router"], "10.20.0.0/24": ["tag:iss-router"], "10.40.0.0/24": ["tag:iss-router"], "10.40.1.0/28": ["tag:iss-router"]}},
     "grants": [
       {"src": ["autogroup:admin"], "dst": ["10.10.0.0/24", "10.40.0.0/24", "10.40.1.0/28"], "ip": ["tcp:22", "tcp:2222", "tcp:6443", "tcp:443"]},
       {"src": ["10.10.0.0/24", "10.40.0.0/24"], "dst": ["10.10.0.0/24", "10.20.0.0/24", "10.40.0.0/24"], "ip": ["*"]}
     ]
   }
   ```

2. Settings → OAuth clients → Generate with scope `auth_keys` (write) and the tag; store the secret with `?ephemeral=false&preauthorized=true` appended (a reusable auth key with the tag works too). The script writes it to the store of every cloud that has a bastion (Secret Manager, the Key Vault `<prefix>-kv-<hex>` that `apply` created, SSM), only through stdin:

   ```bash
   ./scripts/tailscale-key-set.sh
   ```

Each bastion logs itself in (`iss-tailscale-up.service` retries every minute until the key exists) and advertises its subnet (GCP also the Cloud SQL range); `tailscale status` on your machine lists `<prefix>-<cloud>-router`. Then:

```bash
rm -f ~/.ssh/iss_gcp/<prefix>_known_hosts
terraform -chdir=infra output -raw ssh_config > ~/.ssh/iss_gcp/<prefix>.conf
ansible-playbook ansible/playbooks/site.yml
```

Every playbook first imports `preflight.yml`, which opens a TCP connection to every bastion's private IP from your machine; when that fails it stops with `Tailscale route to <cloud> (<subnet>) not reachable: is Tailscale up on this machine and the route approved?`. The inventory is `ansible/inventory/iss.config.yml` (named in `ansible.cfg`) and comes from `config.json` alone (plugin `iss.platform.config`): hosts `<prefix>-<key>` and `<prefix>-<cloud>-jump` at their private IPs as `iss-admin`. `site.yml` configures sshd, fail2ban (bastions with `ssh`) and the Ops Agent (GCP) and checks that Tailscale runs on the bastions (its flags come only from cloud-init: to change routes, tag or hostname recreate the bastion) (`platform.yml`), then k3s (`k3s.yml`, nothing to do for a managed cluster) and the app (`app.yml`).

cloud-init runs once per VM: it creates `iss-admin` (and `jump` on bastions with `ssh`), the sshd drop-in, forwarding, the MSS clamp on `tailscale0` and Tailscale. After changing `admin_cidrs`, `ssh_port`, the key or the bastion settings recreate the VM (`terraform -chdir=infra apply -replace=…`).

Fallback SSH without Tailscale (bastions with `ssh: true`, only from `admin_cidrs`): the `…-via-jump` aliases in `ssh_config`, e.g. `ssh gcp-<prefix>-k3s1-via-jump`; in GCP also `gcloud compute ssh <vm> --tunnel-through-iap` (`terraform -chdir=infra output recovery_ssh`).

Nodes reach Artifact Registry through `iss-registry-auth`, a kubelet credential provider on every node: in GCP with the VM's service account, in Azure with the VM's managed identity exchanged through Workload Identity Federation (pool `<prefix>-nodes-<4 hex>`: a deleted pool ID stays blocked for 30 days) for the node's GCP service account, in AWS the same with the instance role. Its settings are `/etc/iss/registry-auth.json` (no secrets).

### kubectl

With a managed cluster `app.yml` writes `~/.kube/<prefix>-aks.yaml` (`-gke`, `-eks`):

```bash
KUBECONFIG=~/.kube/<prefix>-aks.yaml kubectl get nodes
```

With k3s `k3s.yml` writes `~/.kube/<prefix>-k3s.yaml` pointing to the first server's private IP, reached over Tailscale:

```bash
KUBECONFIG=~/.kube/<prefix>-k3s.yaml kubectl get nodes -L iss.cloud,topology.kubernetes.io/zone
```

Without Tailscale: `./scripts/k3s-tunnel.sh [server]` forwards `127.0.0.1:6443` through that server's bastion (needs `ssh: true` there); use `--server https://127.0.0.1:6443 --tls-server-name <server ip>`.

### Headlamp

Headlamp runs as a desktop app on your machine; nothing is installed in the cluster for it and nothing new is reachable from outside. It gets a read-only kubeconfig: the service account `headlamp-viewer` (namespace `iss-viewer`, created by `app.yml`) is bound to the built-in `view` role, which shows pods, logs, events, deployments and config maps but not Secrets, and cannot change anything.

```bash
./scripts/k3s-viewer-kubeconfig.sh 8
```

The script works with k3s; with a managed cluster open the kubeconfig that `app.yml` wrote. It asks the API server (over Tailscale with the admin kubeconfig) for a token valid for the given hours (1-24, default 8) and writes `~/.kube/<prefix>-viewer.yaml` with mode `0600`; the token is never shown or put on a command line. Install Headlamp from https://headlamp.dev, add that file under its kubeconfig settings; the file points to the first server. When the token expires, run the script again. A leaked file stops working at its expiry; to cut it off earlier, delete and recreate the service account (`kubectl -n iss-viewer delete sa headlamp-viewer` and run `app.yml`).

### Runbooks

```bash
ansible-playbook ansible/playbooks/runbooks/k3s-os-update.yml
ansible-playbook ansible/playbooks/runbooks/fail2ban-unban.yml -e ip=203.0.113.7
```

- `k3s-os-update.yml` (`--limit <vm name>` for one node): drain, upgrade, reboot when `/var/run/reboot-required` exists, wait for `Ready`, uncordon, one node at a time, so two of three etcd members stay up; the bastions last, one at a time.
- `fail2ban-unban.yml`: unbans an address in the sshd jail of the bastions with `ssh`.

### Removing every VM of a cloud

While the config still has the VM there, destroy that cloud's modules (otherwise the provider has dummy credentials and cannot delete them), then change the config and apply:

```bash
terraform -chdir=infra destroy -target=module.vm.module.aws -target=module.bastion.module.aws -target=module.identity.module.aws -target=module.firewall.module.aws -target=module.network.module.aws
```

(Azure: the same with `azure`; the resource group `<prefix>-rg` holds everything.) Remove the router in the Tailscale admin console.

### Kubernetes flavor (k3s, GKE, AKS or EKS)

`kubernetes.type` in `config.json` picks the cluster: `k3s` (the VMs in `vms`, as above) or `managed`, with `kubernetes.cloud` `gcp` (GKE), `azure` (AKS) or `aws` (EKS). A managed cluster has no VMs: `vms` must be `{}` and `public.enabled` false. The chart, Cloud SQL, the secrets and the Cloudflare tunnel stay the same.

```json
"vms": {},
"kubernetes": {"type": "managed", "cloud": "gcp", "version": "1.34", "pod_cidr": "10.12.0.0/16", "service_cidr": "10.13.0.0/20",
               "node_pool": {"machine_type": "medium", "disk_type": "standard", "disk_gb": 30, "count": 2}}
```

AKS: `"cloud": "azure"`, CIDRs that overlap nothing (for example `"pod_cidr": "192.168.0.0/16", "service_cidr": "10.41.0.0/16"`), `clouds.azure.apiserver_subnet_cidr` (a free `/28` inside `vnet_cidr`, for example `10.40.1.0/28`) and `images.gcloud` (the image of the `registry-token` CronJob). The cluster's cloud needs a bastion (`clouds.<cloud>.bastion`), and AKS with Cloud SQL also the GCP one. Machine and disk types are names from `clouds.<cloud>`; AKS ignores `disk_type`.

EKS: `"cloud": "aws"`, for example `"version": "1.36", "pod_cidr": "10.32.0.0/16", "service_cidr": "10.33.0.0/16"`, `clouds.aws.bastion` (for example `{"ip": "10.30.1.9", "ssh": false}`), `images.gcloud` and, with Cloud SQL, the GCP bastion.

- `version` must be in EKS standard support ([list](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html)); at the time of writing 1.35, 1.36 and 1.37 are, 1.34 is not. Terraform sets the upgrade policy `STANDARD`: at the end of standard support AWS upgrades the cluster instead of charging the extended support price.
- `pod_cidr` becomes the second range of the VPC and holds nodes, pods and the API addresses; it must be `/16` to `/23`, in the same private range as `vpc_cidr` (`10.x` with `10.x`), and the region needs two zones in `clouds.aws.region`.
- `terraform` and Ansible use the AWS profile `clouds.aws.profile`; the identity that creates the cluster is its only admin. It needs rights for EKS, IAM roles, EC2, CloudWatch and SNS.

- GKE: zonal cluster `<prefix>-gke` in the GCP subnet with secondary ranges `<prefix>-pods`/`<prefix>-services`, private nodes, private control plane endpoint only (an IP of the GCP subnet), Dataplane V2, node service account `<prefix>-gke-nodes` (reads the registry), release channel `REGULAR`.
- AKS: `<prefix>-aks` (Free tier), Azure CNI Overlay with Cilium, nodes in the Azure subnet with the NAT gateway as outbound, private API through API Server VNet Integration in subnet `<prefix>-apiserver` (the Azure router advertises it), a public DNS name that resolves to that private IP, OIDC issuer on. Nodes cannot pull from Artifact Registry by themselves: the CronJob `iss/registry-token` (every 30 min, GCP service account `<prefix>-wl-registry` through workload identity) writes a short-lived token into Secret `gar-pull` in `iss` and `cert-manager`, which every pod names in `imagePullSecrets`.
- EKS: `<prefix>-eks`, managed node group (Amazon Linux 2023, encrypted disks, IMDSv2 with hop limit 1, so pods cannot take the node role) in two subnets of `pod_cidr` behind the NAT gateway, API endpoint only inside the VPC (its public DNS name resolves to private IPs, the AWS router advertises them; security group `<prefix>-eks-api` lets in the tailnet and the bastion), add-ons `vpc-cni` with NetworkPolicy enforcement, `kube-proxy`, `coredns` and, with `monitoring.cluster`, `amazon-cloudwatch-observability`. Pods get addresses of the VPC. Images are pulled with the same `registry-token` CronJob as on AKS.
- Workload identity: the pool's provider is `cluster-oidc-<4 hex>` with the cluster's own OIDC issuer (Google reads its keys); `k3s-oidc` stays, disabled, so switching back needs no new ID (GCP blocks a deleted provider ID for 30 days).

Tools on your machine: `kubectl`, `helm`, for GKE `gke-gcloud-auth-plugin`, for EKS the `aws` CLI:

```bash
sudo apt-get install -y kubectl google-cloud-cli-gke-gcloud-auth-plugin
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

Tailscale: the API is TCP 443. Add it to your grant and, for AKS, approve the API subnet: `"autoApprovers": {"routes": {…, "10.40.1.0/28": ["tag:iss-router"]}}` and `"ip": ["tcp:22", "tcp:2222", "tcp:6443", "tcp:443"]` with `10.40.1.0/28` in `dst`. For EKS approve `10.30.0.0/24`, `10.30.1.0/28` and `pod_cidr` (`10.32.0.0/16`) the same way. On GKE and AKS pods are not routed, only the nodes, the API and Cloud SQL; on EKS nodes, pods and the API share `pod_cidr`.

Switching (Cloud SQL and its data stay; the k3s VMs or the cluster are deleted):

```bash
terraform -chdir=infra apply
ansible-playbook ansible/playbooks/site.yml
```

Switching into or out of AKS replaces the Azure bastion (it advertises the API subnet). Changing the routes of an AWS bastion that already exists needs `terraform -chdir=infra apply -replace='module.bastion.module.aws[0].aws_instance.bastion'`: its cloud-init runs once. To leave Azure altogether, first destroy its modules as in "Removing every VM of a cloud", adding `-target=module.kubernetes`. Back to k3s: `apply` deletes the cluster and creates the VMs; `plan` shows nothing else.

`app.yml` runs on the host of group `k8s_api`: the first k3s server, or for a managed cluster a local host `<prefix>-gke`/`-aks`/`-eks` that writes the admin kubeconfig `~/.kube/<host>.yaml` (mode 600) and checks `/readyz` first; when that fails it stops with `Cluster API <name> not reachable: is Tailscale up on this machine and the route to <cloud> approved?`. By hand (`terraform -chdir=infra output kubernetes` prints the command):

```bash
gcloud container clusters get-credentials <prefix>-gke --zone <zone> --project <id> --internal-ip
az aks get-credentials -g <prefix>-rg -n <prefix>-aks --admin --file ~/.kube/<prefix>-aks.yaml
aws eks update-kubeconfig --name <prefix>-eks --region <region> --profile <profile> --kubeconfig ~/.kube/<prefix>-eks.yaml
kubectl get --raw /readyz
```

Cost while running: GKE's zonal control plane fee is covered by the free tier credit of one zonal cluster per billing account, AKS Free tier has no control plane fee; the nodes are billed like VMs (two `medium` nodes about 50-70 USD a month), plus the NAT gateway on AKS and EKS. EKS has no free control plane: 0.10 USD an hour, about 73 USD a month.

## 6. App

```bash
ansible-playbook ansible/playbooks/app.yml
KUBECONFIG=~/.kube/<prefix>-aks.yaml kubectl -n iss get pods
```

`app.yml` runs on your machine for a managed cluster and on the first server for k3s; `site.yml` runs it last. The kubeconfig is `~/.kube/<prefix>-aks.yaml`, `-gke.yaml`, `-eks.yaml` or `-k3s.yaml`. The app is a Helm chart (`ansible/collections/ansible_collections/iss/tracker/roles/app_k3s/files/charts/iss`) installed as release `iss`; `HELM_DRIVER=configmap helm --kubeconfig <kubeconfig> -n iss list` (on a k3s server `sudo HELM_DRIVER=configmap helm --kubeconfig /etc/rancher/k3s/k3s.yaml -n iss list`) shows it, and `helm -n cert-manager list` the three cert-manager releases.

- Images: `ui`, `history`, `fetcher` and `iss-secrets` are built locally from `services/` and pushed to `<GCP region name>-docker.pkg.dev/<project>/iss` with a tag equal to their content hash, only when that tag is missing. Manifests name them by that tag. The repository is private: only the node service accounts and, on AKS and EKS, `<prefix>-wl-registry` can read it (`artifactregistry.reader` on this repository, nothing else) and only `terraform` can write. GKE nodes pull with their own service account, AKS and EKS with the short-lived token in Secret `gar-pull`. On k3s the kubelet asks `iss-registry-auth` for a token of the node's GCP service account for every `*.pkg.dev` image, and nothing about the registry is stored in the cluster. Foreign images (`images` and `cert_manager.images`) are copied by tag into `…/iss/mirror/<name>:<tag>` (`docker buildx imagetools create`, only when that tag is missing there; the repository refuses to overwrite a tag), so every pod, cert-manager's included, pulls from the private registry; only the `registry-token` CronJob takes `images.gcloud` from its public source, because it creates the pull token. The system images of the cluster itself come from their public sources.
- Workload identity: each pod has its own Kubernetes service account (`history`, `fetcher`, `ui`, `certbot`, `cloudflared`, `dbadmin`) and a projected token for the audience of the GCP provider (`k3s-oidc` or `cluster-oidc-<4 hex>`) in the pool `<prefix>-k3s-<4 hex>`. Google exchanges it for a token of the GCP service account `<prefix>-wl-<name>`. That is the only way a pod gets GCP access: the nodes' own accounts have no Cloud SQL or secret roles. GCP cannot reach the API server of k3s, so `app.yml` uploads the cluster's signing keys (JWKS) to the provider when they changed (after a recreated cluster); the pods carry a hash of the keys, so the release upgrade restarts them.
- Grants: `history` and `fetcher` log into Cloud SQL as IAM users; `cloudflared` reads `CF_TUNNEL_TOKEN`; `certbot` reads `CLOUDFLARE_API_TOKEN` and reads and writes `LETSENCRYPT_STATE`; `ui` reads `LETSENCRYPT_STATE`; `dbadmin` is a Cloud SQL client only (for the database setup).
- Secrets: `iss-secrets` (in an init container, or as a sidecar with `--every`) writes each value as a `0400` file into a memory volume of the pod. No `Secret` object, ConfigMap, etcd entry, node disk, environment variable or command line holds an app secret. On GKE and k3s `kubectl -n iss get secrets` is empty; on AKS and EKS it shows only `gar-pull`. The other exception is the key of the internal CA (below) in namespace `cert-manager`, next to cert-manager's own webhook certificates and its Helm release records; on k3s etcd encrypts every Secret (`secrets-encryption`), and only cert-manager's service accounts and cluster admins can read that namespace.
- Internal TLS (cert-manager): `app.yml` installs cert-manager, its csi-driver and trust-manager as Helm releases from `https://charts.jetstack.io` with the versions from `cert_manager`, and the images they run come from the mirror. A self-signed `ClusterIssuer` signs one CA (`Certificate iss-ca`, ECDSA P-256, 10 years); `ClusterIssuer iss-ca` signs with it. The `history` pod gets its certificate from the csi-driver: the key is created on the node inside the pod's volume, in memory, and never becomes a Secret; it is valid for a day and renewed automatically, and `history` loads the new pair without a restart. trust-manager copies the CA certificate (not the key) into ConfigMap `iss-ca` of every namespace labelled `iss/trust=true` (`iss`, `cert-manager`). nginx in `ui` connects to `https://history.iss.svc.cluster.local:<HISTORY_PORT>` and checks the certificate against that CA; a pod with another certificate gets 502. When the CA changes, `ui` is restarted (annotation `iss/ca-hash`). `kubectl get certificate -A` and `kubectl -n cert-manager get pods` show the state.
- Placement: no affinity anywhere; on k3s the soft taint `node-role.kubernetes.io/control-plane:PreferNoSchedule` on the servers sends pods to the agents first. The csi-driver runs on every node and keeps the issued keys in `/run/cert-manager-csi-driver` (tmpfs, never on disk).
- Database: each `app.yml` starts a short-lived `dbadmin` pod with the Cloud SQL Auth Proxy, forwards it to `127.0.0.1` on the host that runs `app.yml` and runs the setup (the `postgres` password through the Cloud SQL Admin API if needed, pgmq as a script, hstore, pg_cron, grants, jobs), then deletes the pod. `history` and `fetcher` reach Cloud SQL through a proxy sidecar on `127.0.0.1` with IAM login and no password.
- Network: the namespace allows only the `restricted` pod security level (non-root, read-only root file system, no capabilities). Network policies drop all ingress except cloudflared → `ui` on 443 (Traefik → `ui` in public mode) and `ui` → `history`; egress is open. A CoreDNS rule resolves `iss.<zone>` inside the cluster to the `ui` Service, so cloudflared connects to `https://iss.<zone>:443` and checks the certificate by name.
- Changes: edit `app`, `images`, the chart or the code and run `app.yml`. Objects that are no longer rendered are removed by Helm. A second run reports `changed=0`.
- Rotating a secret: `./scripts/secret-set.sh NAME`, then `kubectl -n iss rollout restart deployment/<name>` for the pods that read it (above).
- Cost: the registry stores a few hundred MB (cents per month, the mirror included); cert-manager, trust-manager and Headlamp are free; Workload Identity Federation and the Security Token Service are free; Cloud SQL is the main extra cost: `db-g1-small` with 10 GB SSD (the example) is about 27-30 USD a month while running, `db-f1-micro` about 10 USD.

## 7. Certificates for the UI

nginx in the `ui` pod listens only on 443 with a Let's Encrypt certificate for `iss.<zone>`. No port is published outside the cluster and the nodes have no external IP; browsers see Cloudflare's certificate, the Let's Encrypt one secures the hop from cloudflared to nginx, and the internal CA of cert-manager (section 6) secures the hop from nginx to `history`. certbot stays for the public name: it already keeps the certificate in Secret Manager across `destroy`, and cert-manager's ACME issuer would store the account key and the certificate in Kubernetes Secrets.

The `certbot` pod (one replica) restores the certificate from `LETSENCRYPT_STATE` at start, issues one through DNS-01 only when none exists for the current host or the CA changed (`tls.staging`), renews every 12 h, and saves the packed state as a new secret version whenever it changes (the two newest versions are kept). The `ui` pod reads that state at start and every 6 h and reloads nginx. So a new certificate is issued only on renewal, also after `destroy`/`apply`. Let's Encrypt allows 5 identical certificates per week. If certbot cannot issue one, `certbot` stays in its init container and `ui` does not start; `kubectl -n iss logs deployment/certbot -c certbot-init` shows why.

### Public mode (no Cloudflare tunnel)

Not needed for the tunnel stand; turn it on only when the UI should be reachable from the internet without Cloudflare Access. Nothing then protects the UI with a login.

1. Set `public.enabled: true` (an agent must exist) and run `terraform -chdir=infra apply`: it creates a regional external passthrough load balancer on TCP 443 with a reserved address (`terraform -chdir=infra output -raw public_ip`), the agents as its backends and a firewall rule for 443 from anywhere to the agents. Port 80 stays closed.
2. In Cloudflare DNS, delete the tunnel's `iss.<zone>` record (or the tunnel's public hostname) and add an `A` record `iss.<zone>` → that address, **DNS only** (grey cloud).
3. `ansible-playbook ansible/playbooks/app.yml`: creates Secret `cert-manager/cloudflare-api-token` from `CLOUDFLARE_API_TOKEN` (the only app secret in the cluster in this mode, applied on stdin) and `ClusterIssuer letsencrypt` (DNS-01; `tls.staging` picks the CA, its account key is Secret `letsencrypt-account`). Traefik (bundled with k3s) listens on 443 of each agent; an `Ingress` for `iss.<zone>` gets its certificate from that issuer into Secret `iss/ui-public-tls` and passes requests to nginx over TLS checked against the internal CA. `certbot` and `cloudflared` are removed; nginx uses a certificate from the internal CA.
4. `kubectl -n iss get certificate ui-public-tls` shows `READY True` within a few minutes; then open `https://iss.<zone>`.

The certificate lives only in the cluster: after `destroy`/`apply` cert-manager issues a new one (Let's Encrypt allows 5 identical certificates per week, so use `tls.staging` while experimenting). Back to the tunnel: `public.enabled: false`, `app.yml` (removes the Ingress, the issuer, the token Secret, the account key and the certificate and brings `certbot` and `cloudflared` back), restore the tunnel's DNS record, then `terraform -chdir=infra apply` (deletes the load balancer and its address).

## 8. Stop

Long break, nothing billed except the state bucket, secrets and the Key Vault's soft-deleted copy:

```bash
terraform -chdir=infra destroy
rm -f ~/.ssh/iss_gcp/<prefix>.conf ~/.ssh/iss_gcp/<prefix>_known_hosts ~/.kube/<prefix>-{aks,gke,eks,k3s,viewer}.yaml
```

Remove the routers from the Tailscale admin console. A destroyed Key Vault stays soft-deleted for 90 days; the next `apply` creates one with another suffix.

## 9. Monitoring

With `monitoring.ops_agent: true` every GCP VM sends CPU, memory, disk and syslog. With `monitoring.cluster: true` a managed cluster is watched by its own cloud: GKE by Cloud Logging and Cloud Monitoring (log-based metrics of the `iss` pods), AKS by Azure Monitor (Log Analytics `<prefix>-logs`, Container Insights for namespace `iss`), EKS by CloudWatch (Container Insights, metric filters, alarms, SNS email; every address must confirm the subscription mail once). `terraform -chdir=infra apply` creates the email channels or action group, the alerts (site 5xx, history unreachable, positions stalled, container errors, node memory/disk/not ready, Cloud SQL) and the dashboards (links: `terraform -chdir=infra output -json monitoring_dashboard_url`); `destroy` deletes them. Settings, alert list, how to test an alert: [docs/monitoring.md](docs/monitoring.md).
