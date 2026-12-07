# ansible

Sets up the VMs that OpenTofu in the repository root creates: Tailscale on the bastions, k3s on the nodes, then the contents of the
cluster. Everything Ansible installs lives in the **`ian.main`** collection (`collections/ansible_collections/ian/main/`); this directory
is the project it is run from: config and inventory.

## Principles

1. **No `group_vars` / `host_vars`.** Variables come from:
   - `../config.json` via the `ian.main.osm_config` lookup (VMs, k3s settings);
   - the OpenTofu outputs via the `ian.main.tofu_output` lookup (`api_address`, `tailscale_authkey`);
   - the role's `defaults/main.yml`.
   No vault: the only secret Ansible needs (the Tailscale auth key) is an OpenTofu output.
2. **IP addresses are never read from `config.json`.** They come from the inventory (`private_ip`, `public_ip`) or from the OpenTofu outputs.
3. **Host names = VM names:** the keys of `config.instances` plus a bastion per cloud, `<config.bastion.name>-<cloud>` (`bastion-gcp`).
4. **Several clouds.** A VM's cloud is the host variable `cloud`. The cluster lives in `config.json` `default_provider` (gcp or aws);
   every cloud with a VM gets its network and its bastion.

## Clouds in the inventory

The clouds `config.json` uses are queried (`default_provider` plus every `cloud` of a VM); `clouds:` in `inventory/multicloud.yml` overrides that.
What a VM needs to be seen:

| | GCP | AWS |
|---|---|---|
| project filter | label `project=<name>` | tag `project=<name>` |
| host name | instance name | tag `Name` |
| group `bastions` | label `role` = `bastion` | tag `role`, same value |
| group `k3s_control_plane` | label `role` = `k3s-control-plane` | tag `role`, same value |
| group `k3s_worker` | label `role` = `k3s-worker-node` | tag `role`, same value |
| credentials | application default credentials | boto3 (`AWS_PROFILE`, environment) |

Host names must be unique across clouds (the bastions are `bastion-gcp` and `bastion-aws`). AWS needs `boto3` for Ansible's Python; credentials from
`aws login` also need `awscrt`, or use a profile with `credential_process`.

## Access

Only the bastions have a public IP. The inventory logs in as `ssh.user` with the private key next to `ssh.public_key` (OpenTofu puts the public half
into the metadata of every VM, or into the AWS key pair) and reaches the private VMs with a `ProxyCommand` through the bastion of their cloud. SSH to the
bastion is allowed from `ssh.bastion_from` (`MY_IP` = the address of whoever ran the last `tofu apply`). This works without Tailscale, so the first
run needs nothing else.

### Tailscale

Every bastion is a Tailscale subnet router for the VPC of its cloud (`providers.<cloud>.cidr`, role `ian.main.bastion`). From a machine on the
tailnet the VMs and the k8s API are reachable by their private addresses: `ssh ubuntu@10.10.0.12`, `kubectl` without a tunnel.

- **OpenTofu** (`modules/tailscale`, only with `tailscale_oauth_client_id` / `tailscale_oauth_client_secret` in `terraform.tfvars`): a reusable,
  pre-authorized auth key with the tag `tailscale.tag` (output `tailscale_authkey`) and, with `tailscale.manage_acl`, the policy of the tailnet:
  the tag, auto-approval of the VPC routes, members may reach everything. **The policy replaces the whole policy file of the tailnet**: with
  rules of your own there, set `manage_acl` to `false` and add the `tagOwners` and `autoApprovers` by hand.
  The OAuth client (admin console → Settings → OAuth clients) needs the scopes `auth_keys` and `policy_file` (write) and the tag.
- **Bastion:** logs in once with that key, advertises the VPC with SNAT: traffic from the tailnet reaches the VMs with the address of the
  bastion, so the VPC needs no route back and the firewall rule "bastion → nodes" (`k3s.bastion_ports`: 22, 6443) decides what is reachable.
- **Your machine:** `sudo tailscale up --accept-routes` (Linux; the apps accept routes in their settings). Then `ip route get 10.10.0.100`
  goes through `tailscale0`.
- VM to VM between clouds is not routed (the VPCs have no route to each other); only the tailnet reaches into each VPC.

## Structure

```
ansible/
├── ansible.cfg                  run commands from this directory
├── inventory/multicloud.yml     dynamic inventory (plugin ian.main.multicloud)
└── collections/ansible_collections/ian/main/    THE COLLECTION: the only place where code lives
    ├── plugins/inventory/multicloud.py   gcp_compute + the bastion ProxyCommand
    ├── plugins/lookup/{osm_config,tofu_output}.py, plugins/plugin_utils/osm.py
    ├── roles/                            common, bastion (Tailscale), k3s
    └── playbooks/                        site, assert_project
```

## Setup (one time)

Before the first `tofu init`, in the repository root (idempotent, safe to re-run):

```bash
gcloud auth login                     # an owner of the project; for AWS also: aws configure / aws sso login
bootstrap/bootstrap.sh                # --aws: prepare AWS even if no VM of config.json is there yet
gcloud storage cp bins/auth-provider-gcp gs://uzhorodosmproject51-tfstate/artifacts/
source terraform.env                  # before every tofu / ansible session
tofu init && tofu apply
```

| Cloud | What `bootstrap/bootstrap.sh` creates (values from `config.json`) |
|---|---|
| GCP, always | project + billing (only if missing: `bootstrap/bootstrap.env`), APIs, the bucket `storage.bucket` (versioned; state under `storage.state_prefix/`, artifacts under `storage.artifacts_prefix/`), the service account `terraform@` that tofu impersonates |
| AWS, when a VM is in AWS | the role `<name>-terraform` (EC2/VPC, ELB, RDS, Secrets Manager, IAM, SSM read) that tofu assumes with your AWS credentials |

`terraform.env` (git-ignored) sets `GOOGLE_IMPERSONATE_SERVICE_ACCOUNT`, `GOOGLE_BACKEND_IMPERSONATE_SERVICE_ACCOUNT` and, with
AWS, `TF_VAR_aws_role_arn`. The state of both clouds stays in the GCS bucket. The VMs may read only `artifacts/` of the bucket.

```bash
cd ansible

# 1. Tools: ansible-core >= 2.18, OpenTofu (or Terraform, then export OSM_TOFU=terraform), gcloud
ansible-galaxy collection install -p collections google.cloud amazon.aws ansible.posix kubernetes.core
#    google-auth and requests must be importable by Ansible's Python (see `ansible --version`), e.g. the distribution packages

# 2. Credentials for the inventory
gcloud auth application-default login

# 3. The ssh key of config.json ssh.public_key; with a passphrase, load it
ssh-add ~/.ssh/id_ed25519
```

## Running

```bash
ansible-inventory --graph                  # gcp, aws, bastions, k3s_control_plane, k3s_worker; empty = nothing running or no access
ansible all -m ansible.builtin.ping        # connectivity through the bastion

ansible-playbook ian.main.site --syntax-check
ansible-playbook ian.main.site --check --diff      # preview
ansible-playbook ian.main.site                     # everything
ansible-playbook ian.main.site --tags bastion      # only Tailscale on the bastions
ansible-playbook ian.main.site --tags k3s          # only the nodes
ansible-playbook ian.main.site --tags monitoring   # only the Ops Agent on the workers
ansible-playbook ian.main.site --tags helm         # only helm and the charts
ansible-playbook ian.main.site --tags manifests    # only the manifests
ansible-playbook ian.main.site --tags kubeconfig   # only the local kubeconfig
```

| Playbook | What it does |
|---|---|
| `ian.main.site` | packages; Tailscale on the bastions; k3s (first server, the other control planes, then workers, one at a time); the Ops Agent on the workers; then on the first server: helm charts, manifests, the local kubeconfig |
| `ian.main.assert_project` | guard (imported first): every VM of `config.json` and the bastion of every cloud is in the inventory, with the same role |

## k3s

An HA cluster with embedded etcd in the cloud of `config.json` `default_provider` (every instance must be there); settings in `config.json` `k3s`. The `role` of a VM in `config.json` becomes its label, the label its
inventory group, the group the kind of node:

| `role` | Node | Service | Registers at |
|---|---|---|---|
| `k3s-control-plane` | server, odd number | `k3s` | another server, by its private address |
| `k3s-worker-node` | agent, any number | `k3s-agent` | the internal load balancer (output `api_address`) |

Control planes also run workloads. Add a worker: a new entry in `config.json` `instances`, `tofu apply`, `ansible-playbook ian.main.site`.

Tasks of the role (`roles/k3s/tasks`):

| File | Runs on | What |
|---|---|---|
| `main.yml` | every node | `config.yaml`, the credential provider, the installer (new node only), the service, waits until the node is Ready |
| `helm.yml` | first server | helm (`k3s_helm_version`, release tarball checked against its sha256) and the releases of `config.json` `k3s.helm_charts` (cert-manager, external-secrets) |
| `manifests.yml` | first server | `k3s_manifests` from the repository's `manifests/`, rendered as Jinja templates, applied in order |
| `kubeconfig.yml` | first server | writes `k3s.kubeconfig` of `config.json` on the machine running ansible (context `<name>-<cloud>`) |

- **New node:** the official installer with `INSTALL_K3S_VERSION` and the token of a server. Installed nodes are never reinstalled,
  upgraded or downgraded; the role keeps `/etc/rancher/k3s/config.yaml` and restarts k3s (one node at a time) when it changes.
- **Rebuilt first server:** it joins a running server instead of starting a second cluster.
- **Rebuilt node with the same name:** delete the old one first (`kubectl delete node <name>`), otherwise the cluster rejects it.
- **Credential provider:** every node downloads `gs://<storage.bucket>/<storage.artifacts_prefix>/auth-provider-gcp` with `gcloud`
  (installed on the nodes, the service account of the VM, which may read only that prefix of the bucket: the state is there too) and
  writes its config, so the kubelet pulls `*.pkg.dev` images without pull secrets. Push the binary (and replace it to update it):
  `gcloud storage cp bins/auth-provider-gcp gs://uzhorodosmproject51-tfstate/artifacts/`, then run again. This needs a GCP service account on the node: a cluster in AWS
  cannot pull these images yet.
- **Kubernetes API:** helm, manifests and the node check use `kubernetes.core` on the first server, against
  `/etc/rancher/k3s/k3s.yaml`, with the python of the venv `/opt/ansible-k8s` (the `kubernetes` client from pip).
- **Secrets:** the cluster pulls them itself. External Secrets Operator (a release of `k3s.helm_charts`) reads the secret manager of the
  cluster cloud (GCP Secret Manager or AWS Secrets Manager, the same secret names) through the ClusterSecretStore `cloud-secrets` and keeps
  each `ExternalSecret` of `manifests/external-secrets/` in sync (every hour, a new version included). No key: it uses the identity of its
  node, which may read every secret of `config.json` `secrets` (the `iam` module): in GCP the service account (metadata server), in AWS the
  instance profile (IMDSv2, hop limit 2 so pods reach it). A new secret: add it to `config.json` `secrets`, give it a value in
  tofu, `tofu apply`, then an `ExternalSecret` and `--tags manifests`. Status: `kubectl get externalsecret -A`; force a sync:
  `kubectl -n <ns> annotate externalsecret <name> force-sync=$(date +%s) --overwrite`.

  | Secret | Keys ← Secret Manager | Used by |
  |---|---|---|
  | `cert-manager/cloudflare-api-token` | `api-token` ← `cloudflare-api-token` (`terraform.tfvars`) | the ClusterIssuers |
  | `osm/osm-history-db` | `url` ← `db-url` (`database` module) | `apps/history` |
  | `osm/osm-backend-01` | `rabbitmq_user`, `rabbitmq_password`, `rabbitmq_url` ← `rabbitmq-*` (generated by tofu) | `backend01/rabbitmq`, `apps/fetcher`, `apps/history` |

  RabbitMQ takes its user and password only when its volume is empty. If the password changes later (or the Secret was created by hand
  before), either delete the PVC `osm/data-osm-rabbitmq-0` and the pod, or set the new password inside:
  `kubectl -n osm exec osm-rabbitmq-0 -- rabbitmqctl change_password osm <rabbitmq_password>`.
- **Helm charts:** `config.json` `k3s.helm_charts`, a list of `{name, chart, repo, version, namespace, values}`, installed in this order
  (`namespace` is created). Add or change an entry, then `--tags helm`. Removing an entry does not remove the release:
  `helm uninstall <name> -n <namespace>` on the first server.
- **Manifests:** `traefik/helm-chart-config.yml`, `apps/namespace.yml`, `external-secrets/*.yml`, `certificates/cluster-issuer.yml`,
  `backend01/*.yml`, `apps/*/*.yml`: rendered as Jinja templates on the machine running ansible, applied like `kubectl apply`. Variables
  in use: `k3s_cluster_cloud` (the provider of `cloud-secrets`), `k3s_tls_issuer` (the Ingress), `k3s_tls_email` (the ClusterIssuers), `k3s_gcp_project`, `k3s_aws_region`.
- **Certificates:** `config.json` `tls.issuer` (`staging` or `prod`) picks the ClusterIssuer of the Ingress (`letsencrypt-<issuer>`).
  Switch it and run `--tags manifests`: the Certificate gets the other issuer and cert-manager issues a new one.
  `tls.email` is the ACME account email of both issuers (Let's Encrypt sends expiry and problem notices there).
- **Traefik** is the one k3s ships, tuned by `traefik/helm-chart-config.yml`: a DaemonSet on the workers (the backends of the
  external load balancer), `externalTrafficPolicy: Local` (the client address reaches it), http → https. Switching from the
  default Deployment recreates the pods: a few seconds without ingress.
- **Not covered:** removing nodes (drain, `kubectl delete node` are manual), upgrades.
- **Kubeconfig:** points to the internal load balancer (`api_address`: `10.10.0.100` in GCP, the DNS name of the NLB in AWS), which is
  in the API certificate; reachable over Tailscale. Cluster, user and context are `<name>-<cloud>` (`k3s-gcp`), so files of several
  clusters merge: `KUBECONFIG=~/.kube/config:~/.kube/k3s-gcp.yaml kubectl config get-contexts`.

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
- **OpenTofu** (`modules/monitoring`): the email channels, the log-based metric `osm_frontend_requests` (label `status_class`),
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
| inventory is empty | VMs not created (`tofu apply`), not running, or no access. Only VMs labelled `project=<config name>` are seen |
| `gce inventory plugin cannot start ... google-auth` | install `google-auth` and `requests` for Ansible's Python |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | the bastion was recreated or got a reused address: check, then `ssh-keygen -R <bastion ip>` |
| `Permission denied (publickey)` | the key is not loaded (`ssh-add`) or differs from `ssh.public_key` |
| ssh times out | your address changed: `tofu apply` updates the firewall |
| `kubectl` times out | not on the tailnet, routes not accepted (`tailscale up --accept-routes`) or the route of the bastion not approved (admin console → Machines) |
| bastion: `OpenTofu has no auth key` | no Tailscale OAuth client in `terraform.tfvars`, or `tofu apply` not run since |
| `tofu ... failed` from `ian.main.tofu_output` | run `tofu init` and `tofu apply` in the repository root |
