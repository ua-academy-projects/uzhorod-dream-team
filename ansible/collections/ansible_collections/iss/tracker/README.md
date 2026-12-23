# iss.tracker

Roles of the ISS position tracker: project checks, the bastions and k3s nodes, the k3s cluster, access to a managed cluster, the app in Kubernetes. Generic OS roles live in `iss.platform`; these roles call them with project values.

Role `config` reads `config.json` with `include_vars` into `iss_config` (file from `iss_config_file`, default env `ISS_CONFIG`, else `config.json` next to the `ansible` directory) and checks it; it runs first in every play. Every other role takes the whole config as `iss_config` (`type: dict, required: true`) and derives what it needs in its own `vars/main.yml`; there are no `group_vars` and no extra vars. Nothing comes from Terraform: VM addresses come from the inventory, the Cloud SQL instance from the Cloud SQL Admin API (`iss.platform.gce_sql_instance_info`, label `iss-prefix`).

## Inventory contract

Built from `config.json` by `iss.platform.config` (no cloud API):

| Name | Meaning |
|---|---|
| group `bastion` | the bastion of every cloud with a `bastion` section (`<prefix>-<cloud>-jump`) |
| group `k3s` | every k3s server |
| group `k3s_agent` | every k3s agent |
| groups `gcp`, `azure`, `aws` | the hosts of each cloud |
| groups `k3s_entry`, `k3s_join` | set by `k3s_cluster` `main` with `group_by`: the entry server and the other servers |
| group `k8s_api` | the host that talks to the Kubernetes API: the first k3s server, or a local host `<prefix>-gke`, `-aks` or `-eks`; with `iss_k8s_flavor`, `iss_k8s_kubeconfig`, `iss_kubectl`, `iss_k8s_become` |
| group `<key>` | the VM of each key of `iss_config.vms` (`k3s1`, …) |
| `iss_internal_ip` (= `ansible_host`), `iss_cloud`, `iss_key`, `iss_region`, `iss_zone` | private IP (reached over Tailscale), cloud, VM key, region and full zone |
| `iss_bastion_ssh` | bastions only: `bastion.ssh` of its cloud |
| `ansible_user`, `ansible_port`, `ansible_ssh_private_key_file`, `ansible_ssh_common_args` | connection, no ProxyCommand |

## Roles

| Role | Entry points | What it does |
|---|---|---|
| `config` | `main` | `include_vars` of `config.json` as `iss_config`, validation against `config.schema.json` with `ansible.utils.validate` (draft 2020-12), then the rules a schema cannot express (filter `iss.tracker.config_errors`, the same messages as Terraform's `layout`, without the CIDR checks) |
| `bastion` | `main`, `tailscale`, `os_update`, `unban` | cloud-init wait, sshd, fail2ban (bastions with `ssh`), Tailscale check: fails unless `Running` (never reads the key; flags only from cloud-init), Ops Agent (GCP) |
| `k3s_node` | `main` | waits for cloud-init, `setup`, sshd, Ops Agent with its built-in config (no Docker) |
| `k3s_cluster` | `main`, `server`, `agent`, `finish` | `main` (servers and agents): reads and checks `K3S_TOKEN` on localhost, refuses an agent with etcd data and a former agent as server, finds the entry server (first server with etcd data, else first server), `group_by` of the servers, installs the kubelet credential provider `iss-registry-auth` (Python, `/usr/local/lib/iss`) with its config and `kubelet-arg` before k3s; `server`: removes the old node of a replaced server, then `iss.platform.k3s` joining the entry server directly (never the load balancer: a backend reaching the ILB IP hairpins to itself); `agent`: removes the old node of a replaced agent, `iss.platform.k3s` with `k3s_role: agent` joining `k3s_cluster_api_url`, waits for `Ready` through the entry server (`kubernetes.core.k8s_info`); servers also get `iss.platform.helm`; `finish`: waits for all servers and agents `Ready`, writes the kubeconfig on localhost, sets the soft taint `node-role.kubernetes.io/control-plane:PreferNoSchedule` on the servers |
| `app_k3s` | `main`, `images`, `mirror`, `registry_pull` | `mirror` (localhost): copies each tag of `images` and `cert_manager.images` that is missing into `<registry>/mirror/` and sets `app_k3s_mirrored`; `main`: builds and pushes the own images to Artifact Registry (only missing content-hash tags), mirrors unless done, keeps the JWKS of the workload identity provider current, finds Cloud SQL, hashes the internal CA, applies the base objects, prepares the database (`postgres` `cloudsql_k3s`), copies the chart `files/charts/iss` to the server (k3s) and installs or upgrades the Helm release `iss` with `kubernetes.core.helm` (TLS to `history`, CA bundle in `ui`, Headlamp viewer; in public mode a Traefik Ingress with a cert-manager certificate instead of certbot and cloudflared), waiting for the rollouts; `registry_pull` (AKS and EKS): the `registry-token` CronJob and the pull secrets `gar-pull` |
| `cert_manager` | `main` | installs cert-manager, its csi-driver and trust-manager as Helm releases (`kubernetes.core.helm`, repo + version) with mirrored images, then the internal CA (`ClusterIssuer iss-ca`) and the trust `Bundle iss-ca`; in public mode also the Cloudflare token Secret (server-side apply on stdin) and `ClusterIssuer letsencrypt`, removed again in tunnel mode |
| `k8s_credentials` | `main` | managed cluster: writes the admin kubeconfig on localhost (`gcloud`, `az` or `aws`) and checks `/readyz` |
| `tailnet_check` | `main` | opens a TCP connection from localhost to every bastion over the Tailscale routes and fails with a hint |
| `os_update` | `main` | `apt` upgrade, reboot only with `/var/run/reboot-required` |
| `postgres` | `cloudsql_k3s` | Cloud SQL setup with `community.postgresql` through a short-lived `dbadmin` pod and `kubectl port-forward` |

`app.yml` runs `config`, `k8s_credentials` (managed cluster), `app_k3s` `mirror` and `registry_pull` (AKS, EKS), `cert_manager` and `app_k3s` on the host of group `k8s_api` (see the project README).

## Variables

### `postgres`

`cloudsql_k3s` applies `postgres_k3s_dbadmin` (a pod with the Cloud SQL Auth Proxy), waits for it and forwards `127.0.0.1:<postgres_k3s_forward_port>` to it. Through that port it sets the `postgres` password with the Cloud SQL Admin API only when the login fails, installs pgmq as a script when the schema comment differs (Cloud SQL has no pgmq extension; `history` is scaled to 0 meanwhile), then hstore, pg_cron, grants and pg_cron jobs. The forward and the pod are always removed; a failed setup starts `history` again and fails the play. Password tasks are `no_log`, and module arguments travel on stdin with pipelining.

| Variable | Default |
|---|---|
| `postgres_env` | from `app_k3s`: `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_FETCHER_USER`, `POSTGRES_PORT`, `CLOUDSQL_INSTANCE`, `PGMQ_VERSION` |
| `postgres_admin_password` | from `app_k3s` (secret `POSTGRES_PASSWORD`) |
| `postgres_k3s_dbadmin` | the Pod manifest, from `app_k3s` |
| `postgres_k3s_history` | namespace and name of the `history` deployment, from `app_k3s` |
| `postgres_k3s_forward_port` | `15432` |
| `postgres_dir` | `/opt/iss` (`app_k3s` sets it) |
| `postgres_install_psycopg` | `true` (`app_k3s` sets `false` for a managed cluster) |
| `postgres_pgmq_sql` | `$ISS_ANSIBLE_CACHE/pgmq/pgmq-<version>.sql` |

### `k3s_cluster`

| Variable | Default |
|---|---|
| `k3s_cluster_token_override` | `""` (empty: the `K3S_TOKEN` secret) |
| `k3s_cluster_kubeconfig_path` | `~/.kube/<prefix>-k3s.yaml` |
| `k3s_cluster_ready_delay`, `k3s_cluster_ready_retries` | `10`, `30` |

### `app_k3s`

| Variable | Default |
|---|---|
| `app_k3s_registry_url` | `""` (`<GCP region name>-docker.pkg.dev/<project.id>/<registry.repository>`) |
| `app_k3s_gcloud` | `gcloud` |
| `app_k3s_images` | `{}` (set by `images`) |
| `app_k3s_wif_audience`, `app_k3s_cloudsql_instance` | `""` (set from GCP) |
| `app_k3s_skip_gcp` | `false` (`true`: no images, mirror, WIF, Cloud SQL or database setup) |
| `app_k3s_mirror_skip` | `false` (use the upstream references without mirroring) |
| `app_k3s_mirrored` | set by `mirror` |
| `app_k3s_wait`, `app_k3s_rollout_timeout` | `true`, `600` |
| `app_k3s_wif_provider_id` | `k3s-oidc` |
| `app_k3s_public_issuer` | `letsencrypt` (ClusterIssuer of the public Ingress) |

### `bastion`

| Variable | Default |
|---|---|
| `bastion_unban_ip` | `""` (set by `fail2ban-unban.yml`) |

### `cert_manager`

| Variable | Default |
|---|---|
| `app_k3s_mirrored` | required (from `app_k3s` `mirror`) |
| `cert_manager_chart_url` | `https://charts.jetstack.io` |
| `cert_manager_public_token` | `""` (empty: the `CLOUDFLARE_API_TOKEN` secret) |
| `cert_manager_wait`, `cert_manager_timeout` | `true`, `300` |
| `cert_manager_render_only` | `false` (`true`: only set `cert_manager_manifests`) |

## Warnings

- Changing `postgres.pgmq_version` reinstalls pgmq and loses queued messages.
