# ISS position tracker on GCP

A bastion, three Ubuntu 26.04 k3s servers and optional k3s agents on Google Cloud (plus a Cloud SQL for PostgreSQL instance in mode `cloudsql`) built with Terraform; Ansible configures the VMs and joins them into one k3s cluster. Every server has embedded etcd, so all three run the control plane and the cluster survives the loss of one. An internal passthrough Network Load Balancer on `k3s.api_ip:6443` spreads API traffic over the healthy servers; agents (worker nodes without control plane or etcd) join and talk to the API through it. Ansible needs only `config.json`, the service account key and the GCP APIs, not the Terraform state, so the two can run on different machines.

| VM | Runs | Role |
|---|---|---|
| `iss-jump` | nothing | SSH bastion, fail2ban, the only VM with an external IP |
| `iss-k3s1`, `iss-k3s2`, `iss-k3s3` | k3s server (control plane, etcd, containerd) | cluster nodes and backends of the API load balancer, reached only through the bastion |
| `iss-agent1` (example) | k3s agent (containerd) | worker node, reaches the API through the load balancer |

The app runs in the cluster (namespace `iss`, playbook `app.yml`, section 6): `ui` (nginx with the Let's Encrypt certificate), `history`, `fetcher`, `certbot` and `cloudflared`, with Cloud SQL, pgmq and hstore. Our images come from a private Artifact Registry repository; foreign images (certbot, cloudflared, the Cloud SQL Auth Proxy, cert-manager's) are copied once by tag into a mirror in that repository, whose tags cannot be overwritten. No Kubernetes `Secret` holds a value: each pod reads its secrets from Secret Manager with its own GCP service account through Workload Identity Federation into a memory volume. The old Docker Compose deployment (`deploy.yml`, `deploy/`, its Ansible roles, section 8) is kept unchanged but is not part of `site.yml` and finds no VMs.

Settings live in `config.json`; secrets live in Google Secret Manager. Terraform and the scripts run as the `terraform` service account with an exported key kept outside the project. Run every command from the repository root in WSL.

## 1. Tools (once per machine)

```bash
sudo apt-get update && sudo apt-get install -y apt-transport-https ca-certificates gnupg curl jq openssl
curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg | sudo gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg
echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" | sudo tee /etc/apt/sources.list.d/google-cloud-sdk.list
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install -y google-cloud-cli terraform python3-venv rsync shellcheck
```

Ansible itself is installed by the scripts into a venv in `~/.cache/iss-ansible` on first use.

Docker: Docker Desktop → Settings → Resources → WSL integration → enable the WSL distro. Check with `docker version`.

## 2. SSH key and login (once per machine)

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

Edit `config.json`:

- `project.id`: leave empty to let bootstrap create a new project, or put an existing project ID.
- `access.admin_cidrs`: your public IP with `/32` (`curl -s ifconfig.me`). SSH to the bastion is open only to these addresses.
- `access.ssh_port`: SSH port of the bastion (internal VMs stay on 22).
- `access.sa_key_file`: where the service account key is written, outside the project (default `../iss-gcp-keys/terraform.json`).
- `domain.zone`: your domain in Cloudflare; `domain.host`: the tunnel host name (`iss`, so the UI is `iss.<zone>`).
- `tls.email`: optional e-mail for Let's Encrypt; `tls.staging: true` uses the test CA while experimenting.
- `app.POSTGRES_BACKEND` `cloudsql`, `QUEUE_BACKEND` `pgmq` and `SESSION_BACKEND` `hstore`: the only combination the k3s app supports (Ansible refuses others); the other values belong to the Compose app.
- `postgres`: database name and the pgmq and pg_cron versions (pg_cron only matters in container mode).
- `registry`: optional; `repository` (default `iss`) and `keep_versions` (default 5, the newest versions of each image kept; older ones are deleted after a day).
- `images`: the foreign images, each `name:tag` (a digest `@sha256:…` is refused). To update one, change the tag and run `app.yml`. `app.yml` copies a tag into the private registry (`…/mirror/<name>:<tag>`) only when it is not there yet, and the repository refuses to overwrite a tag, so a tag moved upstream later never reaches the cluster: the mirror keeps the copy it made first. The cluster pulls only that copy.
- `cert_manager`: versions of the three Helm charts (cert-manager, its csi-driver, trust-manager) and every image they run, as `name:tag` like `images`. To upgrade: new chart versions and the image tags from each chart's `values.yaml`, then `app.yml`.
- Pod placement needs no setting: every k3s server carries the soft taint `node-role.kubernetes.io/control-plane:PreferNoSchedule`, so pods go to the agents first and to a server only when no agent can take them (e.g. while the agent is down or drained).
- `public.enabled`: `false` (the default) serves the UI only through the Cloudflare tunnel. `true` opens it to the internet on port 443 of a public load balancer in front of the agents, with a certificate from cert-manager (section 7); it needs at least one agent.
- `tailscale`: optional; without the section (or with `enabled: false`) nothing about Tailscale is installed and you use the SSH tunnel. `tailscale.enabled: true` makes the bastion a Tailscale subnet router for `k3s.api_ip`, so kubectl and Headlamp reach the API without the tunnel (section 5, kubectl); `tailscale.tag` is its tag in your tailnet (default `tag:iss-k3s`).
- `k3s.credential_provider`: tag and commit of `auth-provider-gcp`, the kubelet plugin that logs nodes into Artifact Registry; it is built from that commit (there are no published binaries).
- `cloudsql`: tier and Postgres version for Cloud SQL; the defaults are the smallest single-zone instance.
- `monitoring.ops_agent`: `true` installs the Google Cloud Ops Agent on every VM (metrics and logs to Cloud Monitoring/Logging) and lets Terraform create the dashboard and alerts; `monitoring.notification_emails` lists the addresses that get the alerts, `monitoring.alerts` turns each alert on or off and sets its threshold and duration (see section 9).
- `vms`: one entry with `"role": "bastion"`, the k3s servers (`"role": "server"`, the default) and any k3s agents (`"role": "agent"`), each with its full `ip` inside `network.subnet_cidr` and its `machine_type` (`e2-medium` in the example; less than 2 GB is refused for servers and agents). The number of servers must be odd and at least 3, for the etcd quorum; agents do not count. To add a worker, add e.g. `"agent2": {"ip": "10.10.0.21", "role": "agent", "machine_type": "e2-medium"}` and run `./scripts/tf.sh apply` and `./scripts/ansible.sh site.yml`. A VM cannot change its role in place: recreate it.
- `k3s.api_ip`: a free address in `network.subnet_cidr` for the API load balancer (`10.10.0.30` in the example).
- `k3s.version`: the k3s release, e.g. `v1.37.2+k3s1` (see https://github.com/k3s-io/k3s/releases). Changing it and running `site.yml` upgrades the servers one at a time, then the agents.
- `app`: ports, intervals and backends of the app; the defaults work.

`config.schema.json` describes every setting. Editors that understand JSON Schema show hints and errors when `config.json` starts with `"$schema": "./config.schema.json"` (as in the example). Every script, Terraform (through `tf.sh`) and Ansible check `config.json` against it before using it and stop with the validator's message, e.g. `$.app.QUEUE_BACKEND: 'kafka' is not one of …`. The first script run (usually `bootstrap.sh`) needs `python3` and `python3-venv` and creates the Python environment in `~/.cache/iss-ansible`: the validator and Ansible with its Galaxy collections, so it takes a minute or two and needs network access.

## 4. Bootstrap (once per project)

```bash
./scripts/bootstrap.sh
```

Use a new project: never point this copy at the project of another stand (the Terraform state of both would share one bucket and prefix). Creates or reuses the project, links billing (pass `--billing-account ID` if you have more than one open account), enables APIs, removes the `default` network, creates the state bucket, the `terraform` service account with the roles it needs (note: Service Account Admin applies to every service account in the project, including `terraform` itself, so keep its key private) and its key at `access.sa_key_file` and the secrets, and disables the default Compute Engine service account (the VMs' own service accounts are created by Terraform). Passwords and the k3s cluster token `K3S_TOKEN` are generated. It also enables Artifact Registry and the Security Token Service and lets `terraform` administer repositories and workload identity pools (Artifact Registry Admin covers every repository in the project; keep the key private). Safe to run again. Rotate the key with `./scripts/sa-key-rotate.sh`.

The app needs the two Cloudflare tokens (value is read from stdin):

```bash
./scripts/secret-set.sh CF_TUNNEL_TOKEN
./scripts/secret-set.sh CLOUDFLARE_API_TOKEN
```

- `CF_TUNNEL_TOKEN`: Zero Trust → Networks → Tunnels → your tunnel → the `eyJh…` part of the install command. The tunnel's public hostname `iss.<zone>` points to service `https://iss.<zone>:443` (type HTTPS, no TLS verification overrides: inside the cluster that name resolves to the `ui` Service and cloudflared checks nginx's certificate). Protect it with Cloudflare Access.
- `CLOUDFLARE_API_TOKEN`: My Profile → API Tokens → Create Token with permission `Zone → DNS → Edit` for your zone only. certbot uses it for the DNS-01 challenge.

## 5. Infrastructure

```bash
./scripts/tf.sh init
./scripts/tf.sh apply
rm -f ~/.ssh/iss_gcp/<prefix>_known_hosts
./scripts/tf.sh output -raw ssh_config > ~/.ssh/iss_gcp/<prefix>.conf
./scripts/ansible.sh site.yml
```

cloud-init only creates the users with their keys and a first sshd drop-in, so Ansible can log in. It runs once: after changing `admin_cidrs`, `ssh_port` or the key recreate the VM, e.g. `./scripts/tf.sh apply -replace='module.vm["jump"].google_compute_instance.this'`. Recreating a k3s server or agent gives it an empty disk; the next `site.yml` removes its old node from the cluster and joins it again (run it without `--limit`: a limited run on servers without etcd data is refused, because it would start a second cluster).

`site.yml` configures sshd, fail2ban (bastion), the guest agent and the Ops Agent (`platform.yml`), then installs k3s on the servers and agents and joins them (`k3s.yml`): the first server starts the cluster, the other servers join it directly one at a time (a server must not join through the load balancer, which would send it back to itself), then the agents join through the load balancer; finally it deploys the app (`app.yml`, section 6). Every node gets the credential provider before k3s starts. It is safe to run again; a second run reports `changed=0` for the servers and agents and `changed=2` for the bastion (adding and removing the temporary key). On the bastion it logs in as `iss-admin` with a metadata key that expires after 15 minutes and is removed at the end of the play; the guest agent then deletes the user, so between runs only `jump` exists there. `./scripts/ansible.sh` prints the `ansible-playbook` command it runs and passes extra arguments on, e.g. `--limit iss-k3s2 --check --diff`.

### kubectl

`k3s.yml` writes the kubeconfig to `~/.kube/iss-k3s.yaml` (pointing to `https://127.0.0.1:6443`). The API is reachable only inside the VPC, so open a tunnel through the bastion in one shell and use kubectl in another:

```bash
./scripts/k3s-tunnel.sh
KUBECONFIG=~/.kube/iss-k3s.yaml kubectl get nodes
```

The tunnel goes to the load balancer (`k3s.api_ip`), which forwards each connection to a healthy server, so it keeps working when one server is down. `./scripts/k3s-tunnel.sh k3s2` goes to one server directly. On a server itself: `sudo k3s kubectl get nodes` (agents have no admin kubeconfig).

### kubectl over Tailscale (instead of the tunnel)

With `tailscale.enabled` the bastion joins your tailnet as `<prefix>-api-router` and offers the route `<k3s.api_ip>/32`; with Tailscale running on Windows, kubectl in WSL reaches the API directly (WSL traffic goes out through Windows). Only the API address is routed; SSH and Ansible still use the bastion's public port, and `k3s-tunnel.sh` keeps working as a fallback. Once:

1. Tailnet policy (admin console → Access controls): add the tag and let it approve its route, e.g. `"tagOwners": {"tag:iss-k3s": ["autogroup:admin"]}` and `"autoApprovers": {"routes": {"10.10.0.30/32": ["tag:iss-k3s"]}}` (use your `k3s.api_ip`).
2. Settings → OAuth clients → Generate with scope `auth_keys` (write) and the tag `tag:iss-k3s`; store the secret with `?ephemeral=false&preauthorized=true` appended (a reusable auth key with that tag works too):

   ```bash
   ./scripts/secret-set.sh TAILSCALE_AUTH_KEY
   ```

3. Add `"tailscale": {"enabled": true}` to `config.json` (or set `enabled` to `true` if the section is there) and run `./scripts/ansible.sh platform.yml` (installs Tailscale on the bastion and brings it up) and `./scripts/ansible.sh k3s.yml` (writes `~/.kube/<prefix>-k3s-ts.yaml` with server `https://<k3s.api_ip>:6443`).
4. Install Tailscale for Windows, log in to the same tailnet and turn on "Use Tailscale subnets".

```bash
KUBECONFIG=~/.kube/iss-k3s-ts.yaml kubectl get nodes
./scripts/k3s-viewer-kubeconfig.sh --direct 8
```

Ansible reads the key from Secret Manager only when the bastion is not logged in yet; it goes to the bastion in a `0600` file under `/run`, `tailscale up --auth-key=file:…` reads it and the file is deleted, so the key is never on a command line or in a log. The bastion keeps its source address towards the API (SNAT), so no firewall rule changes, and no inbound UDP port is opened (Tailscale falls back to its relays). Turning it off (`tailscale.enabled: false` or delete the section, then `platform.yml`, `k3s.yml`) logs the bastion out, removes the package and deletes the `-ts` kubeconfig; remove the machine in the admin console if it is still listed.

### Headlamp

Headlamp runs as a desktop app on your machine; nothing is installed in the cluster for it and nothing new is reachable from outside. It gets a read-only kubeconfig: the service account `headlamp-viewer` (namespace `iss-viewer`, created by `app.yml`) is bound to the built-in `view` role, which shows pods, logs, events, deployments and config maps but not Secrets, and cannot change anything.

```bash
./scripts/k3s-tunnel.sh
./scripts/k3s-viewer-kubeconfig.sh 8
```

The script asks the API server (through the tunnel and the admin kubeconfig) for a token valid for the given hours (1-24, default 8) and writes `~/.kube/<prefix>-viewer.yaml` with mode `0600`; the token is never shown or put on a command line. Install Headlamp from https://headlamp.dev, add that file under its kubeconfig settings and keep the tunnel open while you use it. With Tailscale use `./scripts/k3s-viewer-kubeconfig.sh --direct 8` instead: it needs no tunnel, and the file points to `k3s.api_ip`. When the token expires, run the script again. A leaked file stops working at its expiry; to cut it off earlier, delete and recreate the service account (`kubectl -n iss-viewer delete sa headlamp-viewer` and run `app.yml`).

### Runbooks

```bash
./scripts/ansible.sh runbooks/k3s-os-update.yml
./scripts/ansible.sh runbooks/fail2ban-unban.yml -e ip=203.0.113.7
./scripts/ansible.sh runbooks/bastion-revoke.yml
```

- `k3s-os-update.yml`: package upgrade on every server and agent, one at a time: drain, upgrade, reboot only when Ubuntu asks for it, wait until Ready, uncordon; the bastion goes last. Two of three etcd members stay up all the time.
- `fail2ban-unban.yml`: unbans an address in the bastion's sshd jail. Your own address must be in `admin_cidrs`, which fail2ban never bans.
- `bastion-revoke.yml`: removes the temporary `iss-admin` key from the bastion if a run was interrupted (the key stops working after its expiry anyway).

### Existing k3s stand from before `role` and the load balancer

In `config.json` replace `"bastion": true` with `"role": "bastion"` and add `k3s.api_ip` (until then every script stops at the config check), then:

```bash
./scripts/tf.sh apply -replace='module.vm["jump"].google_compute_instance.this'
ssh-keygen -f ~/.ssh/iss_gcp/<prefix>_known_hosts -R "[<bastion IP>]:<ssh_port>"
./scripts/tf.sh output -raw ssh_config > ~/.ssh/iss_gcp/<prefix>.conf
./scripts/ansible.sh site.yml
```

The bastion is recreated because its list of allowed tunnel targets (now with `k3s.api_ip`) is set once by cloud-init; `apply` also creates the load balancer and its firewall rules and retags the servers in place. `site.yml` adds `k3s.api_ip` to the servers' certificate, which restarts them one at a time.

### Existing k3s stand from before the app

In `config.json` add `images`, `k3s.credential_provider` and, if wanted, `registry` from `config.example.json` and set the backends to `cloudsql`, `pgmq` and `hstore` (until then every script stops at the config check), set the two Cloudflare tokens (section 4), then:

```bash
./scripts/bootstrap.sh
./scripts/tf.sh init
./scripts/tf.sh plan
./scripts/tf.sh apply
./scripts/ansible.sh site.yml
```

`bootstrap.sh` enables the two new APIs and gives `terraform` the new roles. `init` loads the new modules. `plan` adds the repository with read access for the node service accounts, the workload identity pool and provider, the six workload service accounts with their grants and, when the backend was `container`, the Cloud SQL instance; nothing on the VMs changes. `site.yml` installs the credential provider (each k3s restarts once, one at a time) and deploys the app. If the tunnel pointed to the Compose `iss-ui` before, its service stays `https://iss.<zone>:443`.

### Existing k3s stand from before cert-manager

In `config.json` add `cert_manager` from `config.example.json` (until then every script stops at the config check), then:

```bash
./scripts/ansible.sh site.yml
```

`site.yml` turns on `secrets-encryption` in the servers' k3s config (each server restarts once, one at a time), mirrors the foreign images, installs cert-manager, its csi-driver and trust-manager, creates the CA and redeploys the app with TLS between `ui` and `history`. A cluster created before this stored its Secrets unencrypted, so after the run check on one server:

```bash
sudo k3s secrets-encrypt status
```

If it says `Encryption Status: Disabled`, run `sudo k3s secrets-encrypt enable` there and restart k3s on each server, one at a time (`sudo systemctl restart k3s`, wait until `kubectl get nodes` shows it Ready). Then, in either case, rewrite what is already in etcd with the key:

```bash
sudo k3s secrets-encrypt reencrypt
sudo k3s secrets-encrypt status
```

The last command must show `Encryption Status: Enabled` and the same key hash on every server. Nothing costs more: the mirror adds a few hundred MB to the registry.

### Existing k3s stand from before tags, public mode and Tailscale

In `config.json` remove `@sha256:…` from every entry of `images` and `cert_manager.images` (keep `name:tag`), delete the three `*_chart_sha256` keys in `cert_manager`, `placement` and every `vms.<key>.labels`, and add `"public": {"enabled": false}` from `config.example.json` (`tailscale` is optional) (until then every script stops at the config check and names the key), then:

```bash
./scripts/bootstrap.sh
./scripts/tf.sh plan
./scripts/tf.sh apply
./scripts/ansible.sh site.yml
```

`bootstrap.sh` creates the empty `TAILSCALE_AUTH_KEY` secret (used only if you turn Tailscale on). `plan` shows the registry updated in place to refuse overwriting tags; nothing else. `site.yml` sets the soft taint on the servers, switches the charts to `repo` + `version` (the Helm controller upgrades them in place, nothing is reinstalled) and redeploys the app without node affinity; node labels set earlier by `app.yml` stay on the nodes and are harmless (`kubectl label node <name> <key>-` removes one).

The four "Existing stand" subsections below move older Compose stands forward. A k3s stand is always built on a new project and does not need them.

### Existing stand with `.env` files on the VMs

```bash
./scripts/bootstrap.sh
./scripts/tf.sh apply
./scripts/ansible.sh deploy.yml
```

`bootstrap.sh` lets `terraform` grant `roles/secretmanager.secretAccessor`; `apply` gives each app VM read access to its own secrets (no VM restarts when every app VM already has a service account); `deploy.yml` installs `iss-run`, removes `/opt/iss/.env` and `/opt/iss/secrets`, and recreates only the containers whose configuration changed (the certbot containers on `iss-ui` once). If `apply` was skipped, the deploy stops with `secrets not readable on …` before it touches any container.

### Existing stand from before the Ops Agent

Add `"monitoring": {"ops_agent": true}` to `config.json`, then:

```bash
./scripts/bootstrap.sh
./scripts/tf.sh init
./scripts/tf.sh plan
./scripts/tf.sh apply
./scripts/ansible.sh site.yml
```

`bootstrap.sh` enables the Logging and Monitoring APIs and lets `terraform` grant the log and metric writer roles. `init` is needed for a new Terraform module. `plan` shows the moved IAM grants, a service account per VM, VMs updated in place (each stops and starts once to get its account) and a label on Cloud SQL; with a backend that does not need `iss-db` it also destroys `iss-db`. Then recreate the containers once (see `docs/monitoring.md`, step 1).

### Existing stand deployed with `deploy.sh`

```bash
./scripts/bootstrap.sh
./scripts/tf.sh plan
./scripts/tf.sh apply
./scripts/ansible.sh site.yml
```

First edit `config.json` like `config.example.json`: move `cloudsql.database_name` and `cloudsql.pgmq_version` into a new `postgres` section, add `postgres.pg_cron_version`, `app.POSTGRES_BACKEND: "cloudsql"` and `POSTGRES_PORT` in the firewall rules `history → db` and `fetcher → db`. Add `"$schema": "./config.schema.json"` at the top for editor hints. Every script checks the file first and names each key that is still wrong. `bootstrap.sh` creates the new `POSTGRES_HISTORY_PASSWORD` secret. `plan` must show only moved resources and nothing destroyed except `terraform_data.config_check` (a check without a real resource, now replaced by the schema).

### Existing stand created before Ansible

```bash
./scripts/tf.sh apply -replace='module.vm["jump"].google_compute_instance.this'
ssh-keygen -f ~/.ssh/iss_gcp/known_hosts -R "[<bastion IP>]:<ssh_port>"
./scripts/ansible.sh site.yml
```

The bastion needs the new cloud-init (its sshd must accept `iss-admin`); the other VMs only get labels in place. Docker and fail2ban installed earlier by cloud-init are kept.

Recovery without the bastion: `./scripts/tf.sh output -raw iap_ssh` prints the command, e.g. `gcloud compute ssh iss-db --project <id> --zone changeme --tunnel-through-iap`; for the bastion add `--ssh-flag=-p<ssh_port>`.

## 6. App in k3s

```bash
./scripts/ansible.sh app.yml
./scripts/k3s-tunnel.sh
KUBECONFIG=~/.kube/iss-k3s.yaml kubectl -n iss get pods
```

`app.yml` runs on the first server; `site.yml` runs it last. The app is a Helm chart (`ansible/collections/ansible_collections/iss/tracker/roles/app_k3s/files/charts/iss`) installed as release `iss`; on a server `sudo HELM_DRIVER=configmap helm --kubeconfig /etc/rancher/k3s/k3s.yaml -n iss list` shows it, and `helm -n cert-manager list` the three cert-manager releases. A stand from before the chart is recreated (`./scripts/tf.sh destroy`, `./scripts/tf.sh apply`, `./scripts/ansible.sh site.yml`), not migrated.

- Images: `ui`, `history`, `fetcher` and `iss-secrets` are built locally from `services/` and pushed to `<region>-docker.pkg.dev/<project>/iss` with a tag equal to their content hash, only when that tag is missing. Manifests name them by that tag. The repository is private: only the node service accounts can read it (`artifactregistry.reader` on this repository, nothing else) and only `terraform` can write. The kubelet asks the credential provider `auth-provider-gcp` for a token of the node's service account for every `*-docker.pkg.dev` image; nothing about the registry is stored in the cluster. Foreign images (`images` and `cert_manager.images`) are copied by tag into `…/iss/mirror/<name>:<tag>` (`docker buildx imagetools create`, only when that tag is missing there; the repository refuses to overwrite a tag), so every pod, cert-manager's included, pulls from the private registry. k3s's own system images (CoreDNS, pause, local-path, metrics-server, the Helm job) still come from their public sources.
- Workload identity: each pod has its own Kubernetes service account (`history`, `fetcher`, `ui`, `certbot`, `cloudflared`, `dbadmin`) and a projected token for the audience of the GCP provider `k3s-oidc` in the pool `<prefix>-k3s-<4 hex>`. Google exchanges it for a token of the GCP service account `<prefix>-wl-<name>`. That is the only way a pod gets GCP access: the nodes' own accounts have no Cloud SQL or secret roles. GCP cannot reach the API server, so `app.yml` uploads the cluster's signing keys (JWKS) to the provider when they changed (after a recreated cluster); the pods carry a hash of the keys, so the release upgrade restarts them.
- Grants: `history` and `fetcher` log into Cloud SQL as IAM users; `cloudflared` reads `CF_TUNNEL_TOKEN`; `certbot` reads `CLOUDFLARE_API_TOKEN` and reads and writes `LETSENCRYPT_STATE`; `ui` reads `LETSENCRYPT_STATE`; `dbadmin` is a Cloud SQL client only (for the database setup).
- Secrets: `iss-secrets` (in an init container, or as a sidecar with `--every`) writes each value as a `0400` file into a memory volume of the pod. No `Secret` object, ConfigMap, etcd entry, node disk, environment variable or command line holds an app secret. `kubectl -n iss get secrets` is empty. The one exception is the key of the internal CA (below) in namespace `cert-manager`, next to cert-manager's own webhook certificates and its Helm release records; etcd encrypts every Secret (`secrets-encryption`), and only cert-manager's service accounts and cluster admins can read that namespace.
- Internal TLS (cert-manager): `app.yml` installs cert-manager, its csi-driver and trust-manager as Helm releases from `https://charts.jetstack.io` with the versions from `cert_manager`; Helm on the server downloads the charts, and the images they run come from the mirror. A self-signed `ClusterIssuer` signs one CA (`Certificate iss-ca`, ECDSA P-256, 10 years); `ClusterIssuer iss-ca` signs with it. The `history` pod gets its certificate from the csi-driver: the key is created on the node inside the pod's volume, in memory, and never becomes a Secret; it is valid for a day and renewed automatically, and `history` loads the new pair without a restart. trust-manager copies the CA certificate (not the key) into ConfigMap `iss-ca` of every namespace labelled `iss/trust=true` (`iss`, `cert-manager`). nginx in `ui` connects to `https://history.iss.svc.cluster.local:<HISTORY_PORT>` and checks the certificate against that CA; a pod with another certificate gets 502. When the CA changes, `ui` is restarted (annotation `iss/ca-hash`). `kubectl get certificate -A` and `kubectl -n cert-manager get pods` show the state.
- Placement: no affinity anywhere; the soft taint on the servers (section 3) sends pods to the agents first. The csi-driver runs on every node and keeps the issued keys in `/run/cert-manager-csi-driver` (tmpfs, never on disk).
- Database: each `app.yml` starts a short-lived `dbadmin` pod with the Cloud SQL Auth Proxy, forwards it to `127.0.0.1` on the server and runs the same setup as the Compose app (the `postgres` password through the Cloud SQL Admin API if needed, pgmq as a script, hstore, pg_cron, grants, jobs), then deletes the pod. `history` and `fetcher` reach Cloud SQL through a proxy sidecar on `127.0.0.1` with IAM login and no password.
- Network: the namespace allows only the `restricted` pod security level (non-root, read-only root file system, no capabilities). Network policies drop all ingress except cloudflared → `ui` on 443 (Traefik → `ui` in public mode) and `ui` → `history`; egress is open. A CoreDNS rule resolves `iss.<zone>` inside the cluster to the `ui` Service, so cloudflared connects to `https://iss.<zone>:443` exactly as before.
- Changes: edit `app`, `images`, the chart or the code and run `app.yml`. Objects that are no longer rendered are removed by Helm. A second run reports `changed=0`.
- Rotating a secret: `./scripts/secret-set.sh NAME`, then `kubectl -n iss rollout restart deployment/<name>` for the pods that read it (above).
- Cost: the registry stores a few hundred MB (cents per month, the mirror included); cert-manager, trust-manager and Headlamp are free; Workload Identity Federation and the Security Token Service are free; Cloud SQL is the main extra cost: `db-g1-small` with 10 GB SSD (the example) is about 27-30 USD a month while running, `db-f1-micro` about 10 USD.

## 7. Certificates for the UI

nginx in the `ui` pod listens only on 443 with a Let's Encrypt certificate for `iss.<zone>`. No port is published outside the cluster and the VMs have no external IP; browsers see Cloudflare's certificate, the Let's Encrypt one secures the hop from cloudflared to nginx, and the internal CA of cert-manager (section 6) secures the hop from nginx to `history`. certbot stays for the public name: it already keeps the certificate in Secret Manager across `destroy`, and cert-manager's ACME issuer would store the account key and the certificate in Kubernetes Secrets.

The `certbot` pod (one replica) restores the certificate from `LETSENCRYPT_STATE` at start, issues one through DNS-01 only when none exists for the current host or the CA changed (`tls.staging`), renews every 12 h, and saves the packed state as a new secret version whenever it changes (the two newest versions are kept). The `ui` pod reads that state at start and every 6 h and reloads nginx. So a new certificate is issued only on renewal, also after `destroy`/`apply`. Let's Encrypt allows 5 identical certificates per week. If certbot cannot issue one, `certbot` stays in its init container and `ui` does not start; `kubectl -n iss logs deployment/certbot -c certbot-init` shows why.

### Public mode (no Cloudflare tunnel)

Not needed for the tunnel stand; turn it on only when the UI should be reachable from the internet without Cloudflare Access. Nothing then protects the UI with a login.

1. Set `public.enabled: true` (an agent must exist) and run `./scripts/tf.sh apply`: it creates a regional external passthrough load balancer on TCP 443 with a reserved address (`./scripts/tf.sh output -raw public_ip`), the agents as its backends and a firewall rule for 443 from anywhere to the agents. Port 80 stays closed.
2. In Cloudflare DNS, delete the tunnel's `iss.<zone>` record (or the tunnel's public hostname) and add an `A` record `iss.<zone>` → that address, **DNS only** (grey cloud).
3. `./scripts/ansible.sh app.yml`: creates Secret `cert-manager/cloudflare-api-token` from `CLOUDFLARE_API_TOKEN` (the only app secret in the cluster in this mode, applied on stdin) and `ClusterIssuer letsencrypt` (DNS-01; `tls.staging` picks the CA, its account key is Secret `letsencrypt-account`). Traefik (bundled with k3s) listens on 443 of each agent; an `Ingress` for `iss.<zone>` gets its certificate from that issuer into Secret `iss/ui-public-tls` and passes requests to nginx over TLS checked against the internal CA. `certbot` and `cloudflared` are removed; nginx uses a certificate from the internal CA.
4. `kubectl -n iss get certificate ui-public-tls` shows `READY True` within a few minutes; then open `https://iss.<zone>`.

The certificate lives only in the cluster: after `destroy`/`apply` cert-manager issues a new one (Let's Encrypt allows 5 identical certificates per week, so use `tls.staging` while experimenting). Back to the tunnel: `public.enabled: false`, `app.yml` (removes the Ingress, the issuer, the token Secret, the account key and the certificate and brings `certbot` and `cloudflared` back), restore the tunnel's DNS record, then `./scripts/tf.sh apply` (deletes the load balancer and its address).

## 8. Older app (Docker Compose)

This section describes the Compose deployment of the earlier stand. It is not in `site.yml`, and with k3s there are no Compose VMs for it. `app-compose.yml` and `os-update.yml` in `runbooks/` belong to it too. Its certificate handling is the same as in section 7, done by the `letsencrypt` role around each deploy of `iss-ui`.

```bash
./scripts/ansible.sh deploy.yml
./scripts/ansible.sh deploy.yml --limit iss-history
./scripts/backfill-positions.sh 24
```

- `deploy.yml` renders and checks the `compose.yaml` of every VM before it changes any of them, then deploys `iss-db`, `iss-history`, `iss-fetcher`, `iss-ui` one by one. Images are built locally and copied to a VM only when they changed; a repeated run changes nothing.
- No VM holds a file with secret values. `/opt/iss/compose.yaml` has the non-secret values filled in and refers to secrets as `${NAME:?}`; `/opt/iss/secrets.list` names them. `iss-run` reads them from Secret Manager with the VM's service account and starts the command with them in its environment; `iss-compose` is `iss-run docker compose` for `/opt/iss`, and the systemd unit `iss.service` runs `iss-compose up -d` at boot. On a VM use `sudo iss-compose ps`, `sudo iss-compose logs history` and so on, not plain `docker compose`.
- Rotating a secret: `./scripts/secret-set.sh NAME`, then `sudo systemctl restart iss` on each VM that uses it (`/opt/iss/secrets.list` shows which). `REDIS_PASSWORD`, `CF_TUNNEL_TOKEN` and `CLOUDFLARE_API_TOKEN` take effect with that alone. RabbitMQ and the container-mode Postgres create their admin user only on an empty volume, so a new `RABBITMQ_USER`/`RABBITMQ_PASSWORD` also needs the user changed inside RabbitMQ, and a new `POSTGRES_PASSWORD` needs `deploy.yml` (which sets it).
- Postgres setup runs with the deploy through the `community.postgresql` modules: on `iss-history` for Cloud SQL (hstore, pgmq, pg_cron; a failed setup starts `history` again with the old schema and stops the run), on `iss-db` for container mode (roles `history`/`fetcher` with their passwords, extensions, pg_cron jobs).
- After changing `QUEUE_BACKEND` or `SESSION_BACKEND` run `deploy.yml`, unless the change creates or removes `iss-db`; after changing `POSTGRES_BACKEND`, or a change that creates or removes `iss-db`, run `./scripts/tf.sh apply`, then `site.yml`. Containers of the backend you turned off are removed.
- `backfill-positions.sh` loads past positions into Postgres through `iss-history` in either mode.
- `https://iss.<zone>`: the UI through Cloudflare Tunnel and Access.
- `./scripts/docker-stats.sh` shows containers, memory and disk of the app VMs.
- UI development: `cd services/ui && HISTORY_URL=http://localhost:8081 npm run dev` with `ssh -N -L 8081:127.0.0.1:8080 gcp-iss-history`.

## 9. Stop

Short break, data kept (disks, the bastion IP and Cloud SQL storage are still billed):

```bash
P=$(jq -r .project.id config.json)
gcloud compute instances stop iss-jump iss-k3s1 iss-k3s2 iss-k3s3 iss-agent1 --project "$P" --zone changeme
gcloud sql instances patch "$(./scripts/tf.sh output -raw cloudsql_connection_name | cut -d: -f3)" --activation-policy=NEVER --project "$P"
```

The last command is only for `cloudsql`. Start again with `instances start` (all three servers together, so etcd has its quorum) and `--activation-policy=ALWAYS`.

Long break, nothing billed except the state bucket and secrets (Postgres data is deleted in both modes; the registry is deleted with its images, which the next `app.yml` pushes again; a deleted workload identity pool keeps its name for 30 days, so the new one gets another random suffix):

```bash
./scripts/tf.sh destroy
rm -f ~/.ssh/iss_gcp/<prefix>.conf ~/.ssh/iss_gcp/<prefix>_known_hosts ~/.kube/<prefix>-k3s.yaml ~/.kube/<prefix>-k3s-ts.yaml
```

## 10. Monitoring

With `monitoring.ops_agent: true` every VM sends CPU, memory, disk and syslog. `./scripts/tf.sh apply` creates the email channels, the alerts and the dashboard `iss overview` (link: `./scripts/tf.sh output -raw monitoring_dashboard_url`); `destroy` deletes them. Settings, alert list, how to test an alert and the optional uptime check: [docs/monitoring.md](docs/monitoring.md). A stand whose monitoring was made by hand in the console needs the steps in section 9 there once.
