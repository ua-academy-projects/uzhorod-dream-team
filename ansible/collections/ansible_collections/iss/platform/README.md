# iss.platform

Base OS configuration for Ubuntu VMs in GCP, Azure and AWS: inventory from config.json, sshd, fail2ban, k3s, Helm and the Google Cloud Ops Agent. Nothing in it is specific to the ISS application; the project roles and the app deploy live in `iss.tracker`, which calls these roles with project values.

Requires ansible-core 2.19 or newer and `community.general`. The module and the inventory plugin need `google-auth` and `requests` on the controller.

## Inventory plugin

`iss.platform.config` builds the inventory from the project's `config.json` without any network call: hosts `<name_prefix>-<key>` for every VM and `<name_prefix>-<cloud>-jump` for the bastion of every cloud with VMs, each at its private IP (reached through Tailscale subnet routers), groups by VM key, `k3s`, `k3s_agent`, `bastion` and cloud; group `k8s_api` holds the host that talks to the Kubernetes API (the first k3s server, or a local host `<name_prefix>-gke`, `-aks` or `-eks`). The file name must end with `config.yml` or `config.yaml`; the standard `auto` plugin loads it.

| Option | Default | Meaning |
|---|---|---|
| `config_file` | env `ISS_CONFIG` | path of config.json |
| `admin_user` | `iss-admin` | `ansible_user` of every host |
| `ssh_private_key_file` | `access.ssh_public_key` without `.pub` | key for every host |
| `known_hosts` | `~/.ssh/iss_gcp/<name_prefix>_known_hosts` | known_hosts file |

Host variables: `ansible_host` and `iss_internal_ip` (the same private IP), `iss_cloud`, `iss_key`, `iss_region`, `iss_zone`, `ansible_port` (22, `access.ssh_port` on bastions), `ansible_ssh_private_key_file`, `ansible_ssh_common_args` (`UserKnownHostsFile`, `IdentitiesOnly`); bastions also `iss_bastion_ssh`. The key and known_hosts paths must not need shell quoting.

```yaml
plugin: iss.platform.config
admin_user: iss-admin
```

## Modules

`iss.platform.gce_sql_instance_info` lists the Cloud SQL instances of a project through the Cloud SQL Admin API (`instances.list`, paged), filtered by user labels, and returns `instances: [{name, connection_name, state, private_ip}]`. It changes nothing and supports check mode. API errors fail with Google's message.

## Roles

| Role | What it does | Variables (defaults) |
|---|---|---|
| `sshd` | owns one drop-in, checks it with `sshd -t` and restores the previous file if the check fails; optionally replaces `ssh.socket` with `ssh.service` (needed for a port other than 22) | `sshd_allow_users` (required), `sshd_port` (22), `sshd_options` (no passwords, no root, no agent or X11 forwarding), `sshd_extra_options` ([]), `sshd_disable_socket` (false), `sshd_config_path` (`/etc/ssh/sshd_config.d/10-iss.conf`) |
| `fail2ban` | installs fail2ban, logs to syslog, enables the sshd jail | `fail2ban_ignoreip` ([]), `fail2ban_port` (22), `fail2ban_bantime` (1h), `fail2ban_findtime` (10m), `fail2ban_maxretry` (5) |
| `ops_agent` | adds Google's apt repository `google-cloud-ops-agent-<codename>-<version>` (key in `/etc/apt/keyrings`, `signed-by`), installs `google-cloud-ops-agent`, writes `ops_agent_config` as `/etc/google-cloud-ops-agent/config.yaml` (merged over the built-in host metrics and syslog) and restarts the agent on change; when disabled removes package, repository and key. The VM needs a service account with `roles/logging.logWriter` and `roles/monitoring.metricWriter` | `ops_agent_enabled` (true), `ops_agent_config` ({}), `ops_agent_repo_codename` (the `distribution_release` fact), `ops_agent_repo_version` (`all`), `ops_agent_key_url`, `ops_agent_key_file` (`/etc/apt/keyrings/google-cloud-ops-agent.asc`) |
| `k3s` | downloads the k3s binary of `k3s_version` from GitHub releases into `/usr/local/lib/k3s/<version>`, checks it against `sha256sum-amd64.txt`, links `/usr/local/bin/k3s`; writes `/etc/rancher/k3s/token` (0600), `config.yaml` (token file, node name and IP; a server adds TLS SANs and kubeconfig 0600, an agent `server`; `k3s_extra_config` over it) and, only on a server without etcd data, `config.yaml.d/10-join.yaml` (`cluster-init` or `server`); systemd unit `k3s` running `k3s server` or `k3s agent`; restarts on change one host at a time and, on a server, waits for `Ready` (an agent has no admin kubeconfig; the caller checks it) | `k3s_role` (`server`, or `agent`, which needs `k3s_server_url`), `k3s_version`, `k3s_token` (no_log), `k3s_node_ip` (required), `k3s_server_url` ("": new cluster), `k3s_node_name` (inventory name), `k3s_tls_san` ([]), `k3s_extra_config` ({}), `k3s_release_url`, `k3s_ready_retries` (30), `k3s_ready_delay` (10) |
| `helm` | installs the Python packages the `kubernetes.core` modules need from apt and the Helm binary of `helm_version` (download checked by sha256, only when `helm version` differs) into `/usr/local/bin/helm` | `helm_version` (`v4.3.2`), `helm_sha256`, `helm_python_packages` (`python3-kubernetes`, `python3-yaml`), `helm_cache_dir` (`/var/cache/iss-helm`) |

Every role validates its variables with `meta/argument_specs.yml`.

