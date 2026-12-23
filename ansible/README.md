# ansible

Sets up what Terraform in the repository root creates: Tailscale on the bastions, k3s on the nodes (`kubernetes.engine: k3s`; a managed
cluster, GKE or AKS, has no nodes to set up), then, from this machine, the contents of the cluster. Everything Ansible installs lives in the **`ian.main`** collection (`collections/ansible_collections/ian/main/`); this directory
is the project it is run from: config and inventory.

## Principles

1. **No `group_vars` / `host_vars`.** Variables come from:
   - `../config.json` via the `ian.main.osm_config` lookup (VMs, k3s settings);
   - the Terraform outputs via the `ian.main.tf_output` lookup (`api_address`, `tailscale_authkey`, `wif_pool`, `wif_provider`, `wif_audience`);
   - the role's `defaults/main.yml`.
   No vault: the only secret Ansible needs (the Tailscale auth key) is a Terraform output.
2. **IP addresses are never read from `config.json`.** They come from the inventory (`private_ip`, `public_ip`) or from the Terraform outputs.
3. **Host names = VM names:** the keys of `config.instances` plus a bastion per cloud, `<config.bastion.name>-<cloud>` (`bastion-gcp`).
4. **Several clouds.** A VM's cloud is the host variable `cloud`. The cluster lives in `config.json` `default_provider` (gcp, aws or azure);
   every cloud with a VM, or with the database (`managed_db.cloud`), gets its network and its bastion.

## Clouds in the inventory

The clouds `config.json` uses are queried (`default_provider` plus every `cloud` of a VM); `clouds:` in `inventory/multicloud.yml` overrides that.
What a VM needs to be seen:

| | GCP | AWS | Azure |
|---|---|---|---|
| project filter | label `project=<name>` | tag `project=<name>` | tag `project=<name>` |
| host name | instance name | tag `Name` | VM name |
| group `bastions` | label `role` = `bastion` | tag `role`, same value | tag `role`, same value |
| group `k3s_control_plane` | label `role` = `k3s-control-plane` | tag `role`, same value | tag `role`, same value |
| group `k3s_worker` | label `role` = `k3s-worker-node` | tag `role`, same value | tag `role`, same value |
| credentials | application default credentials | boto3 (`aws login`, `AWS_PROFILE`, environment) | `az login` (or `AZURE_*` variables) |

The plugins of the clouds need their Python packages in the Python of Ansible: `google-auth`, `requests` (GCP), `boto3` (AWS), the whole
`requirements.txt` of `azure.azcollection` (Azure: it imports all its SDK at once, and a single missing package stops it). The venv below has
them all. Azure reads only the resource group `<name>-rg` of Terraform. The variables `name` and `tags` of the cloud plugins are reserved
names in Ansible: the inventory renames them `<cloud>_name`, `<cloud>_tags` (`azure_tags`). The nodes of GKE (label `goog-gke-node`) are
left out: GKE looks after them.

Host names must be unique across clouds (the bastions are `bastion-gcp` and `bastion-aws`). AWS credentials from `aws login` also need
`awscrt` (in `requirements.txt`): without it the plugin of AWS fails, the inventory is empty and every playbook stops at "Inventory is not
empty"; `ansible-inventory --graph -vvv` names the missing package. The tags of AWS hosts are `ec2_tags`.

## Access

Only the bastions have a public IP. The inventory logs in as `ssh.user` with the private key next to `ssh.public_key` (Terraform puts the public half
into the metadata of every VM, or into the AWS key pair) and reaches the private VMs with a `ProxyCommand` through the bastion of their cloud. SSH to the
bastion is allowed from `ssh.bastion_from` (`MY_IP` = the address of whoever ran the last `terraform apply`). This works without Tailscale; the
contents of the cluster (role `platform`) do not: they go to the private API from this machine.

### Tailscale

Every bastion is a Tailscale subnet router for the VPC of its cloud (`providers.<cloud>.cidr`, and the Cloud SQL range on the GCP one;
Terraform output `bastion_routes`, role `ian.main.bastion`). From a machine on the
tailnet the VMs and the k8s API are reachable by their private addresses: `ssh ubuntu@10.10.0.12`, `kubectl` without a tunnel.

- **Terraform** (`modules/tailscale`, only with `tailscale_oauth_client_id` / `tailscale_oauth_client_secret` in `terraform.tfvars`): a reusable,
  pre-authorized auth key with the tag `tailscale.tag` (output `tailscale_authkey`) and, with `tailscale.manage_acl`, the policy of the tailnet:
  the tag, auto-approval of the VPC routes, members may reach everything. **The policy replaces the whole policy file of the tailnet**: with
  rules of your own there, set `manage_acl` to `false` and add the `tagOwners` and `autoApprovers` by hand.
  The OAuth client (admin console → Settings → OAuth clients) needs the scopes `auth_keys` and `policy_file` (write) and the tag.
- **Bastion:** logs in once with that key, advertises the VPC with SNAT: traffic from the tailnet reaches the VMs with the address of the
  bastion, so the VPC needs no route back and the firewall rule "bastion → nodes" (`kubernetes.k3s.bastion_ports`: 22, 6443) decides what is reachable.
- **Your machine:** `sudo tailscale up --accept-routes` (Linux; the apps accept routes in their settings), before the first full run: the role
  `platform` needs it for both engines. Then `ip route get <address of the API>` goes through `tailscale0` (`api_address` may be a name: `getent hosts` gives its address). GKE lets in only the address of the
  bastion (authorized networks), AKS its security group, and the bastion source-NATs the tailnet to it. The database is reached the same way (port 5432).
- VM to VM between clouds is not routed, with one exception: a database in another cloud than the cluster. Then the private subnet of
  the cluster sends the database range to its bastion (route of `modules/routes`), both bastions accept the routes of each other
  (`bastion_tailscale_accept_routes`), the bastion of the database source-NATs into its VPC, and the policy has a grant from the VPC of
  the cluster to the database (port 5432). Every bastion clamps the TCP MSS on `tailscale0` (unit `tailscale-mss-clamp`, the tunnel has
  an MTU of 1280) and uses a loose `rp_filter`.

## Structure

```
ansible/
├── ansible.cfg                  run commands from this directory
├── inventory/multicloud.yml     dynamic inventory (plugin ian.main.multicloud)
├── helm-diff.gpg                key of the helm-diff releases (Setup)
└── collections/ansible_collections/ian/main/    THE COLLECTION: the only place where code lives
    ├── plugins/inventory/multicloud.py   gcp_compute + the bastion ProxyCommand
    ├── plugins/lookup/{osm_config,tf_output}.py, plugins/plugin_utils/osm.py
    ├── roles/                            common, bastion (Tailscale), k3s, monitoring (VMs); platform (this machine)
    └── playbooks/                        site, assert_project
```

## Setup (one time)

The infrastructure first, in the order of [../README.md](../README.md#deploy): `bootstrap/bootstrap.sh`, the root module.

| Cloud | What `bootstrap/bootstrap.sh` creates (values from `config.json`) |
|---|---|
| GCP, always | project + billing (only if missing: `bootstrap/bootstrap.env`), APIs, the bucket `storage.bucket` (versioned; the state, under the prefix of `backend.tf`), the service account `terraform@` that Terraform and Ansible impersonate |
| AWS, when a VM, the cluster or the database is in AWS (otherwise: `--aws`) | the role `<name>-terraform` (EC2/VPC, ELB, RDS, IAM, SSM read, EKS) that Terraform assumes with your AWS credentials |
| Azure, the same (otherwise: `--azure`) | the resource providers registered in `providers.azure.subscription_id`; Terraform works there as your own `az login` |

`terraform.env` (git-ignored) sets `GOOGLE_IMPERSONATE_SERVICE_ACCOUNT`, `GOOGLE_BACKEND_IMPERSONATE_SERVICE_ACCOUNT`, `OSM_GCP_ADMIN_SA`
(gcloud of `--tags wif`, and the kubeconfig of GKE) and, with AWS, `TF_VAR_aws_role_arn`. The state of every cloud stays in the GCS bucket; no VM may read it.

```bash
cd ansible

# 1. Tools: Terraform, gcloud (Azure: az), and Ansible in a venv of this directory, pinned by requirements.txt (ansible-core and
#    the Python packages of the GCP and AWS plugins and of kubernetes.core), requirements.yml (the collections, into ./collections) and the requirements.txt
#    of azure.azcollection (its Azure SDK). Not the ansible of the distribution: it lacks most of the Azure SDK.
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
ansible-galaxy collection install -r requirements.yml -p collections
pip install -r collections/ansible_collections/azure/azcollection/requirements.txt
#    every new shell: . .venv/bin/activate (`ansible --version` shows the python of .venv)

# 2. helm (4, or 3.17+) and its plugin helm-diff (3.14.0+), for both engines: the role platform runs them here and stops without
#    them. helm 4 checks the signature with the key of this directory
#    (C5645EF4 7482257A 1F806D2B EA17A2A2 06AFF8CD, expires 2028-06-14). Skip it when `helm plugin list` already
#    shows diff >= 3.14.0; an older one first goes away with `helm plugin uninstall diff`: with two copies helm loads no plugins
V=3.15.16; D=$(mktemp -d)
curl -fL --output-dir "$D" --remote-name-all \
  "https://github.com/databus23/helm-diff/releases/download/v$V/diff-$V-linux-amd64.tgz"{,.prov}
helm plugin install "$D/diff-$V-linux-amd64.tgz" --keyring helm-diff.gpg
#    managed also, GKE: gcloud components install gke-gcloud-auth-plugin
#                  AKS: kubelogin (https://github.com/Azure/kubelogin), `az aks install-cli` installs it
#                  EKS: the AWS CLI v2 (`aws`), logged in (`aws login` or AWS_PROFILE)

# 3. Credentials for the inventory
gcloud auth application-default login      # Azure: az login

# 4. The ssh key of config.json ssh.public_key; with a passphrase, load it
ssh-add ~/.ssh/id_ed25519

# 5. The way to the private API of the cluster
sudo tailscale up --accept-routes
```

## Running

```bash
ansible-inventory --graph                  # gcp, aws, azure, bastions, k3s_control_plane, k3s_worker; empty = nothing running or no access
ansible all -m ansible.builtin.ping        # connectivity through the bastion

ansible-playbook ian.main.site --syntax-check
ansible-playbook ian.main.site --check --diff      # preview of the VMs; the contents of the cluster are skipped
ansible-playbook ian.main.site                     # everything
ansible-playbook ian.main.site --tags bastion      # only Tailscale on the bastions
ansible-playbook ian.main.site --tags k3s          # k3s: only the nodes and the Workload Identity provider
ansible-playbook ian.main.site --tags wif          # k3s: only the Workload Identity provider (managed: made by Terraform)
ansible-playbook ian.main.site --tags monitoring   # k3s: only the Ops Agent on the workers
ansible-playbook ian.main.site --tags helm         # the charts, the platform and the osm chart
ansible-playbook ian.main.site --tags platform     # only the platform (templates/manifests of the role platform)
ansible-playbook ian.main.site --tags osm          # only the osm chart (charts/osm)
ansible-playbook ian.main.site --tags kubeconfig   # only the local kubeconfig
```

| Playbook | What it does |
|---|---|
| `ian.main.site` | packages; Tailscale on the bastions; k3s (first server, the other control planes, then workers, one at a time); the Ops Agent on the workers; the Workload Identity provider; the local kubeconfig; then from this machine: helm charts, the platform, the osm chart. Managed: no k3s, Ops Agent or provider |
| `ian.main.assert_project` | guard (imported first): every VM of `config.json` and the bastion of every cloud is in the inventory, with the same role (managed: only the bastions) |

## k3s

An HA cluster with embedded etcd in the cloud of `config.json` `default_provider` (every instance must be there); settings in `config.json` `kubernetes.k3s`, only with `kubernetes.engine: k3s`. The `role` of a VM in `config.json` becomes its label, the label its
inventory group, the group the kind of node:

| `role` | Node | Service | Registers at |
|---|---|---|---|
| `k3s-control-plane` | server, odd number | `k3s` | another server, by its private address |
| `k3s-worker-node` | agent, any number | `k3s-agent` | the internal load balancer (output `api_address`) |

Control planes also run workloads. Add a worker: a new entry in `config.json` `instances`, `terraform apply`, `ansible-playbook ian.main.site`.

Tasks of the role (`roles/k3s/tasks`):

| File | Runs on | What |
|---|---|---|
| `main.yml` | every node | `config.yaml`, the installer (new node only), the service, waits until the node is Ready |
| `wif.yml` | first server | the OIDC provider `<name>-<cloud>` of the cluster in the pool of Terraform (output `wif_pool`), from its issuer and public keys (gcloud as `OSM_GCP_ADMIN_SA`) |
| `kubeconfig.yml` | first server | writes `kubernetes.kubeconfig` of `config.json` on the machine running ansible (context `<name>-<cloud>`) |

- **New node:** the official installer with `INSTALL_K3S_VERSION` and the token of a server. Installed nodes are never reinstalled,
  upgraded or downgraded; the role keeps `/etc/rancher/k3s/config.yaml` and restarts k3s (one node at a time) when it changes.
- **Rebuilt first server:** it joins a running server instead of starting a second cluster.
- **Rebuilt node with the same name:** delete the old one first (`kubectl delete node <name>`), otherwise the cluster rejects it.
- **Workload Identity Federation (every cloud):** the pool `<name>-clusters-<hex>` (Terraform) has the OIDC provider of the cluster with its
  public keys (managed: both made by Terraform, the rest is for k3s), created and kept up to date by `--tags wif` (part of the full run). A new cluster has new keys: the next run updates them.
  gcloud runs as `terraform@` (`OSM_GCP_ADMIN_SA`, needs `roles/iam.workloadIdentityPoolAdmin`; your login needs
  `roles/iam.serviceAccountTokenCreator` on it, both from bootstrap).
- **Not covered:** removing nodes (drain, `kubectl delete node` are manual), upgrades.
- **Kubeconfig** (`--tags kubeconfig`): points to the internal load balancer (`api_address`: `10.10.0.100` in GCP, the DNS name of the NLB in AWS), which is
  in the API certificate; reachable over Tailscale. Cluster, user and context are `<name>-<cloud>` (`k3s-gcp`), so files of several
  clusters merge: `KUBECONFIG=~/.kube/config:~/.kube/k3s-gcp.yaml kubectl config get-contexts`.

## Contents of the cluster

The role `platform` runs on this machine for both engines, with the kubeconfig of `kubernetes.kubeconfig`. It starts with checks:
helm and helm-diff, a kubeconfig with the address of this cluster (output `api_address`), the API answers over Tailscale (waits up to
`platform_api_timeout` seconds). Then, in this order: the releases of `kubernetes.helm_charts` (Traefik is one of them), the manifests, the osm chart.

- **Kubeconfig of GKE** (`roles/platform/tasks/kubeconfig.yml`, `--tags kubeconfig`): `gcloud container clusters get-credentials --internal-ip`,
  renamed to the context `<name>-<cloud>`. No credentials in it: `gke-gcloud-auth-plugin` takes tokens as `terraform@` (`OSM_GCP_ADMIN_SA`)
  with your gcloud login.
- **Kubeconfig of AKS** (same file and tag): `az aks get-credentials --public-fqdn`, then `kubelogin convert-kubeconfig -l azurecli`: tokens of
  your own `az login`, which must be the user that ran `terraform apply` (only that user gets the role of the administrator).
- **Kubeconfig of EKS** (same file and tag): `aws eks update-kubeconfig --role-arn $TF_VAR_aws_role_arn`: `aws eks get-token` signs every
  call as the role `<name>-terraform`, assumed with your AWS credentials; the access entry of the cluster is that of whoever ran
  `terraform apply`. The preflight checks those credentials (`aws sts get-caller-identity`).
- **AWS Load Balancer Controller (EKS):** a release of the role itself (`platform_aws_lbc_version`), right before Traefik and after
  cert-manager, which gives the certificate of its webhooks. It makes the NLB of the Service of Traefik (`templates/traefik/aws.yaml.j2`):
  pods as targets, the Elastic IP of Terraform in one public subnet, cross-zone, client IP kept (without it `loadBalancerSourceRanges`
  would be ignored). Its AWS role comes by EKS Pod Identity (modules/kubernetes/aws). Before destroying the cluster uninstall Traefik
  while the controller runs: only it deletes the NLB.
- **Pull secret (every cloud):** `templates/manifests/60-gar-pull.yaml.j2`: External Secrets turns a token of the ServiceAccount `osm/gar-puller` into a
  GCP access token (generator `GCRAccessToken`) and keeps the Secret `osm/gar-pull`, renewed every 30 minutes; the DaemonSets of
  `charts/osm` name it in `imagePullSecrets`.
- **Secrets:** the cluster pulls them itself. External Secrets Operator (a release of `kubernetes.helm_charts`) reads GCP Secret Manager, in
  every cloud, through the ClusterSecretStore `cloud-secrets` and keeps each `ExternalSecret` (`charts/osm/templates/external-secrets.yaml`, `40-cloudflare-api-token` of the platform) in sync
  (every hour, a new version included). No key, and not the account of the node (every pod reaches the metadata server): the
  ServiceAccount `external-secrets/gsm-reader` through Workload Identity Federation, in GCP too, which may read the secrets with `cluster: true` in `config.json` `secrets`. A new secret: add it there, give it
  a value (`module "secrets"` of `main.tf`, or by hand), `terraform apply`, then an `ExternalSecret` in the chart and `--tags osm`.
  Status: `kubectl get externalsecret -A`; force a sync: `kubectl -n <ns> annotate externalsecret <name> force-sync=$(date +%s) --overwrite`.

  | Secret | Keys ← Secret Manager | Used by |
  |---|---|---|
  | `cert-manager/cloudflare-api-token` | `api-token` ← `cloudflare-api-token` (`terraform.tfvars`) | the ClusterIssuers |
  | `osm/osm-history-db` | `url` ← `db-url` (`database` module) | `osm-history` |
  | `osm/osm-backend-01` | `rabbitmq_user`, `rabbitmq_password`, `rabbitmq_url` ← `rabbitmq-*` (generated by Terraform) | `osm-rabbitmq`, `osm-fetcher`, `osm-history` |

  RabbitMQ takes its user and password only when its volume is empty. If the password changes later (or the Secret was created by hand
  before), either delete the PVC `osm/data-osm-rabbitmq-0` and the pod, or set the new password inside:
  `kubectl -n osm exec osm-rabbitmq-0 -- rabbitmqctl change_password osm <rabbitmq_password>`.
- **Helm charts:** `config.json` `kubernetes.helm_charts`, a list of `{name, chart, repo, version, namespace, values}`, installed in this order
  (`namespace` is created). Optional: `values_file`, a YAML file of values relative to the root of the repository (`values` go over it),
  and `timeout`, how long helm waits for the release (`10m0s`; default `5m0s`). Add or change an entry, then `--tags helm`. Removing an
  entry does not remove the release: `helm uninstall <name> -n <namespace>`.
- **Platform** (`roles/platform/templates/manifests`, `--tags platform`): the namespace `osm`, the ClusterSecretStore with
  `external-secrets/gsm-reader`, the Cloudflare token and the ClusterIssuers, the pull secret `gar-pull`. Rendered as Jinja templates on
  the machine running ansible, applied like `kubectl apply`, in the order of `platform_manifests`. Variables in use: `platform_tls_email`,
  `platform_gcp_project`, `platform_gcp_region`, `platform_wif_audience`. A file removed from the list stays in the cluster: `kubectl delete` it.
- **GKE with the database in another cloud** (`roles/platform/tasks/ip_masq.yml`, `--tags platform`): the DaemonSet `kube-system/ip-masq-agent`
  and its ConfigMap, so that the pods reach the database with the address of their node (`platform_non_masquerade_cidrs`: where they keep
  their own). With the database back in GCP only the ConfigMap is removed: the agent then restores the default of GKE. Do not delete the
  DaemonSet by hand, its rules would stay on the nodes.
- **The application** (`charts/osm`, release `osm` in the namespace `osm`, `--tags osm`): installed from the repository with
  `kubernetes.core.helm`. Values from `platform_osm_values`: `image.registry` (Artifact Registry of `providers.gcp`),
  `imagePullSecrets`, `ingress.host` (`dns.domains[0]`), `ingress.clusterIssuer` (`tls.issuer`); the image tag is the `appVersion` of
  `Chart.yaml`. The release does not wait: without a database
  `osm-history` stays in `CreateContainerConfigError`. Objects from the earlier manifests are adopted (`take_ownership`).
  Check: `helm -n osm status osm`, `helm -n osm get values osm`. Locally: `helm template osm charts/osm --set image.registry=r --set ingress.host=h`.
- **Certificates:** `config.json` `tls.issuer` (`staging` or `prod`) picks the ClusterIssuer of the Ingress (`letsencrypt-<issuer>`).
  Switch it and run `--tags osm`: the Certificate gets the other issuer and cert-manager issues a new one.
  `tls.email` is the ACME account email of both issuers (Let's Encrypt sends expiry and problem notices there).
- **Traefik:** the release `traefik` of `kubernetes.helm_charts` for both engines: a DaemonSet, `externalTrafficPolicy: Local` (the client
  address reaches it), http → https. The role merges the values of the engine over those of the config, and they win:
  `templates/traefik/k3s.yaml.j2` or `<cloud>.yaml.j2`. The release must keep the name `traefik`, the role checks it. Helm does not
  upgrade the CRDs of a chart: with a new chart version apply those of its `crds/` by hand.
- **Traefik, managed:** its Service makes the load balancer of the cloud, on the static address of Terraform, taken by its name (output
  `managed_cluster`). GKE: the class `networking.gke.io/l4-regional-external` and the tier of that address (Premium). AKS: the resource
  group of that address (`<name>-rg`). Both: `loadBalancerSourceRanges` from the output `ingress_cidrs`: after a change of your IP
  `terraform apply`, then `--tags helm`.
- **Traefik, k3s:** the one k3s ships is disabled (`disable: [traefik]` in `config.yaml` of the servers), ServiceLB stays and serves the
  Service on 80/443 of the nodes; the pods run on the workers only (the backends of the external load balancer). A cluster that still
  runs the built-in one: `--tags k3s`, wait until `helm -n kube-system ls` no longer shows `traefik`, then `--tags helm`; there is no ingress in between.

## Monitoring

`config.json` `monitoring` (GCP only): two alerts, sent to `notification_emails`.

| Alert | Data | Fires when |
|---|---|---|
| `nginx_5xx_share` | access log of nginx in the `osm-frontend` pods | 5xx / all requests > `threshold` for `duration_s` (no requests: no data, no alert) |
| `cloudsql_disk` | `cloudsql.googleapis.com/database/disk/utilization` | disk utilization > `threshold` for `duration_s` |

- **Ops Agent** (role `ian.main.monitoring`, workers, `monitoring.ops_agent`): reads the container logs
  `/var/log/containers/osm-frontend-*_osm_frontend-*.log`, parses the CRI prefix and the nginx format `main`, and writes the log
  `osm_frontend_access` (`jsonPayload.status`, `method`, `path`, ...). No syslog, no host metrics. Needs `roles/logging.logWriter`
  (and `roles/monitoring.metricWriter` for the health of the agent) in `iam.roles` of the workers.
- **Terraform** (`modules/monitoring`): the email channels, the log-based metric `osm_frontend_requests` (label `status_class`),
  the alert policies (PromQL ratio for 5xx, a threshold for the disk).
- Logs: Logs Explorer, `logName="projects/<project>/logs/osm_frontend_access"`; 5xx only: add `jsonPayload.status=~"^5"`.
  Alerts: Monitoring → Alerting. A new email channel gets a confirmation email from Google first.
- If nginx changes its `log_format`, change the regex in `roles/monitoring/templates/config.yaml.j2`: unparsed lines are not counted.

## How a role is structured

- Variables have the **role name as a prefix** (`k3s_version`): role variables are global within a play.
- `defaults/main.yml` is the public interface (can be overridden); `vars/main.yml` holds internal constants.
- `meta/argument_specs.yml` holds types, `required`, `no_log`; it is validated **before** the tasks run.

## Troubleshooting

| Symptom | Cause / solution |
|---|---|
| inventory is empty | VMs not created (`terraform apply`), not running, or no access. Only VMs labelled `project=<config name>` are seen |
| `gce inventory plugin cannot start ... google-auth` | Ansible runs without the venv: `. .venv/bin/activate` (or `pip install -r requirements.txt` in it) |
| `azure.azcollection cannot import the Azure SDK in <python>` (older: `name 'AzureCliCredential' is not defined`) | the venv is not active, or its Azure SDK is missing or older than the collection: `pip install -r collections/ansible_collections/azure/azcollection/requirements.txt` |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | the bastion was recreated or got a reused address: check, then `ssh-keygen -R <bastion ip>` |
| `Permission denied (publickey)` | the key is not loaded (`ssh-add`) or differs from `ssh.public_key` |
| ssh times out | your address changed: `terraform apply` updates the firewall |
| `kubectl` times out, or `The API of the cluster ... does not answer` | not on the tailnet, routes not accepted (`tailscale up --accept-routes`) or the route of the bastion not approved (admin console → Machines) |
| the name of the API (AKS) does not resolve, though Tailscale is up | the router drops public names with private addresses (DNS rebinding): another resolver, or the address in `/etc/hosts` |
| `helm and its plugin helm-diff ... are needed` | Setup, step 2 |
| `<kubeconfig> points to ..., the API of this cluster is ...` | the cluster was rebuilt, or it is the file of another one: `--tags kubeconfig` |
| `Failed to import the required Python library (kubernetes)` | `pip install -r requirements.txt` in the venv |
| bastion: `Terraform has no auth key` | no Tailscale OAuth client in `terraform.tfvars`, or `terraform apply` not run since |
| `terraform ... failed` from `ian.main.tf_output` | `terraform` in the PATH (or `OSM_TERRAFORM`); `terraform init` and `apply` in the repository root |
