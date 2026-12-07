# Monitoring

With `monitoring.ops_agent: true` in `config.json`:

- Ansible installs the Ops Agent on every VM (the bastion and the k3s servers). It sends host metrics (CPU, memory, disk, network) and syslog to Cloud Logging and Cloud Monitoring. Logs of the pods are not collected yet.
- Terraform (module `infra/modules/monitoring`) creates one email notification channel per address, the alert policies and the dashboard `<prefix> overview`. `./scripts/tf.sh destroy` deletes them with the stand (alerts first, so `agent missing` does not fire during a destroy).

Every VM gets the service account `<prefix>-<key>` with `roles/logging.logWriter` and `roles/monitoring.metricWriter` (Terraform `iam`).

The log-based metrics of the Compose app (`iss_nginx_requests`, `iss_positions`, `iss_container_errors`) and their alerts are gone with the move to k3s; they come back when the app runs in the cluster and its logs are collected.

## 1. Check the agents

1. **Monitoring → VM Instances**: every VM of the stand shows the Ops Agent as installed and running (a few minutes after `site.yml`).
2. **Monitoring → Metrics explorer**: `agent.googleapis.com/memory/percent_used`, filter `state = used`, grouped by `metadata.system_labels.name` (the VM name; `instance_name` exists only on `compute.googleapis.com` metrics): one line per VM.
3. **Logging → Logs Explorer**: `resource.type="gce_instance" log_id("syslog")` shows the syslog of every VM, including the `k3s` unit on the servers.

## 2. Settings

All in `monitoring` of `config.json`; change, then `./scripts/tf.sh apply`. `config.schema.json` checks the values.

| Key | Meaning |
|---|---|
| `notification_emails` | One email channel per address; every alert notifies all of them. `[]`: alerts open incidents in the console only. |
| `alerts.<key>.enabled` | Create the policy. |
| `alerts.<key>.threshold` | See the table below; absent for alerts without one. |
| `alerts.<key>.duration_s` | Seconds the condition must hold before an incident opens (multiple of 60, 0 fires at once). |

| Alert key | Fires when | Threshold | Default | Severity |
|---|---|---|---|---|
| `agent_missing` | a VM sends no Ops Agent uptime metric | — | 300 s | CRITICAL |
| `disk_percent` | a disk of a VM (snap `loop` devices excluded) above threshold | percent | 85, 300 s | WARNING |
| `memory_percent` | memory of a VM above threshold | percent | 90, 300 s | WARNING |
| `cloudsql_cpu` | Cloud SQL CPU utilization above threshold (mode `cloudsql`) | fraction 0–1 | 0.8, 300 s | WARNING |
| `cloudsql_disk` | Cloud SQL disk utilization above threshold (mode `cloudsql`) | fraction 0–1 | 0.85, 300 s | WARNING |

The keys `nginx_5xx_share`, `history_unreachable`, `positions_stalled` and `app_errors` are refused by the schema.

Each policy is named `<prefix> <title>`, carries the label `iss-prefix`, closes by itself 30 min after the condition clears, and its email has the subject `[<prefix>] <title>` and what to check. `agent_missing` fires when a VM is stopped or deleted on purpose and closes 30 min later. `agent_missing.duration_s` must be at least 120 (an API limit). The disk alert skips snap `loop` devices, which are always 100 % used.

## 3. Dashboard

`./scripts/tf.sh output -raw monitoring_dashboard_url` prints the link to `<prefix> overview`. Rows:

1. Open incidents of the stand's alerts and a table of the current root disk use per VM.
2. VMs: CPU, memory and root disk over time; memory and disk are grouped by the VM name, which the default legend shows (legend templates with `${metadata.…}` do not resolve after grouping). CPU is the share of the VM's own CPU allotment: shared-core types such as `e2-micro` and `e2-medium` go above 100 % while they burst. Disk shows only the root file system (`sda1`); `/boot/efi` (`sda15`), `/boot` (`sda16`) and snap `loop` devices are left out. The `disk used` alert still watches every file system except `loop`, so a full `/boot` still sends an email.
3. Cloud SQL disk (gauge, red above `alerts.cloudsql_disk.threshold`), CPU, memory, connections (mode `cloudsql` only). Cloud SQL reports CPU, memory and disk as fractions from 0 to 1, so the dashboard sets `unitOverride` `10^2.%` to show them in percent; the alert thresholds stay fractions (`0.8` = 80 %).

Changes made in the console are overwritten by the next `tf.sh apply`; change `infra/modules/monitoring/modules/dashboard/main.tf` instead.

## 4. Testing an alert

- `agent_missing`: `gcloud compute instances stop <prefix>-k3s3 --zone <zone>`; the email arrives after `duration_s`; start the VM again. The cluster keeps answering with two of three servers.
- **Monitoring → Alerting** shows the incidents; they close by themselves once the condition clears.

## 5. Cost and turning it off

- Cloud Logging ingestion has a free allotment per project per month (50 GiB at the time of writing); syslog of four VMs is far less. Ops Agent metrics are chargeable Monitoring metrics with a free allotment per billing account; check the current Cloud Observability pricing page.
- To turn it all off: `"ops_agent": false`, `./scripts/tf.sh apply` (deletes the dashboard, alerts and channels, then the agent service accounts and grants; VMs restart without a service account), then `./scripts/ansible.sh site.yml` (removes the package and repository).
