# Monitoring

Two switches in `monitoring` of `config.json`:

- `ops_agent: true`: the Ops Agent on every GCP VM (the bastion and the k3s servers) sends host metrics and syslog to Cloud Logging and Cloud Monitoring; the VM and Cloud SQL alerts and the dashboard `<prefix> overview` live in Cloud Monitoring. Nodes in Azure or AWS are not covered by it.
- `cluster: true` (managed cluster only, no effect with k3s): the cluster's own cloud collects the pods' logs and the nodes' metrics and alerts on them.
  - GKE: Cloud Logging and Cloud Monitoring. The cluster sends system and workload logs (`logging_config`); Terraform creates the log-based metrics `iss_nginx_requests`, `iss_nginx_request_time`, `iss_positions`, `iss_container_errors` (only pods in namespace `iss` of `<prefix>-gke`), the app and node alerts and adds rows to `<prefix> overview`.
  - AKS: Azure Monitor. Terraform creates the Log Analytics workspace `<prefix>-logs` (30 days), turns on Container Insights (`oms_agent`, managed identity) with the data collection rule `<prefix>-ci` (namespace `iss` only, `ContainerLogV2`, pod and node inventory, perf, every minute; created after the cluster, because Azure rejects it with `InvalidPayload: Data collection rule is invalid` while the workspace is only just created), the action group `<prefix>-alerts`, the log and metric alerts and the workbook `<prefix> overview`.
  - EKS: CloudWatch. Terraform installs the add-on `amazon-cloudwatch-observability` (Container Insights with enhanced metrics; Fluent Bit sends only the logs of namespace `iss`; Application Signals off), creates the log groups `/aws/containerinsights/<prefix>-eks/application` and `/performance` (30 days), metric filters into the metric namespace `<prefix>/app`, the alarms, the SNS topic `<prefix>-alerts` and the dashboard `<prefix>-overview`.

Terraform module `infra/modules/monitoring` is a wrapper with the children `gcp` (VM, Cloud SQL and GKE), `azure` (AKS) and `aws` (EKS); `terraform -chdir=infra destroy` deletes everything with the stand. Nothing runs in the cluster for monitoring besides the clouds' own agents.

Every GCP VM gets the service account `<prefix>-<key>` with `roles/logging.logWriter` and `roles/monitoring.metricWriter` (Terraform `iam`).

## 1. Check the data

GCP VMs:

1. **Monitoring → VM Instances**: every VM of the stand shows the Ops Agent as installed and running (a few minutes after `site.yml`).
2. **Monitoring → Metrics explorer**: `agent.googleapis.com/memory/percent_used`, filter `state = used`, grouped by `metadata.system_labels.name`: one line per VM.
3. **Logging → Logs Explorer**: `resource.type="gce_instance" log_id("syslog")`.

GKE:

1. **Logging → Logs Explorer**: `resource.type="k8s_container" resource.labels.namespace_name="iss"`; nginx access lines have `jsonPayload.status`, Go lines are `textPayload` with `msg="position stored"`.
2. **Logging → Log-based metrics**: the four `iss_*` metrics count from the moment they exist (no backfill).

AKS:

1. **Kubernetes service → Monitoring → Insights**: nodes and the `iss` pods (a few minutes after `apply`).
2. **Log Analytics workspace `<prefix>-logs` → Logs**: `ContainerLogV2 | where PodNamespace == "iss" | take 20`.

EKS:

1. **CloudWatch → Container Insights**: cluster `<prefix>-eks` with its nodes and pods (a few minutes after `apply`).
2. **CloudWatch → Log groups → `/aws/containerinsights/<prefix>-eks/application`**: JSON records with `kubernetes.container_name`; nginx access lines have `log_processed.status`, Go lines the text in `log`.
3. `kubectl -n amazon-cloudwatch get pods`: `cloudwatch-agent` and `fluent-bit` on every node.

## 2. Settings

All in `monitoring` of `config.json`; change, then `terraform -chdir=infra apply`. `config.schema.json` checks the values.

| Key | Meaning |
|---|---|
| `ops_agent` | Ops Agent on GCP VMs and their alerts. |
| `cluster` | Monitoring of a managed cluster in its own cloud. |
| `notification_emails` | GCP: one email channel per address; Azure: one action group with one receiver per address; AWS: one SNS subscription per address, active only after its owner confirms the mail from AWS. `[]`: alerts open incidents in the console only. |
| `alerts.<key>.enabled` | Create the alert. |
| `alerts.<key>.threshold` | See the table below; absent for alerts without one. |
| `alerts.<key>.duration_s` | GCP: seconds the condition must hold (multiple of 60, 0 fires at once). Azure: the look-back window, at least 5 and at most 60 minutes (rounded up to 5, 10, 15, 30, 45 or 60 minutes for log alerts, 5, 15, 30 or 60 for metric alerts). AWS: seconds the condition must hold, rounded up to whole periods of 5 minutes (`node_not_ready`: 1 minute). |

| Alert key | Fires when | Where | Threshold | Default | Severity |
|---|---|---|---|---|---|
| `nginx_5xx_share` | share of nginx responses with 5xx over 5 minutes above threshold, with at least 20 requests | GKE, AKS, EKS | fraction 0–1 | 0.05, 300 s | WARNING |
| `history_unreachable` | nginx answered 502 or 504 at least 3 times in the last 5 minutes | GKE, AKS, EKS | — | 0 s | CRITICAL |
| `positions_stalled` | history stored no position in the last 5 minutes (AKS: the window) | GKE, AKS, EKS | — | 600 s | CRITICAL |
| `app_errors` | error lines of the `iss` containers in 5 minutes above threshold | GKE, AKS, EKS | lines | 5, 300 s | WARNING |
| `pod_restarts` | one `iss` pod restarted more than threshold times within `duration_s` (look-back window in every cloud; EKS: one alarm per workload) | GKE, AKS, EKS | restarts | 2, 900 s | WARNING |
| `agent_missing` | a VM sends no Ops Agent uptime metric | GCP VMs | — | 300 s | CRITICAL |
| `disk_percent` | a VM disk (snap `loop` devices excluded) or a cluster node's disk above threshold | GCP VMs, GKE, AKS, EKS | percent | 85, 300 s | WARNING |
| `memory_percent` | memory of a VM or of a cluster node above threshold | GCP VMs, GKE, AKS, EKS | percent | 90, 300 s | WARNING |
| `node_not_ready` | a cluster node is not ready (AKS, EKS) or sends no metrics (GKE, EKS) | GKE, AKS, EKS | — | 300 s | CRITICAL |
| `cloudsql_cpu` | Cloud SQL CPU utilization above threshold (mode `cloudsql`) | GCP | fraction 0–1 | 0.8, 300 s | WARNING |
| `cloudsql_disk` | Cloud SQL disk utilization above threshold (mode `cloudsql`) | GCP | fraction 0–1 | 0.85, 300 s | WARNING |

Node memory counts non-evictable memory only (page cache left out); on AKS the node alerts are split by node. On GKE `node_not_ready` also fires when a node is removed on purpose (upgrade, resize) and closes 30 min later. For a cluster, `disk_percent`, `memory_percent` and `node_not_ready` create the alerts `node disk used`, `node memory used`, `node not ready`; with GCP VMs as well, the VM alerts exist next to them.

Error lines are lines matching `level=ERROR| (ERROR|FATAL|PANIC):|[[](error|crit|alert|emerg)]` (Go `slog` errors and nginx error log); position lines contain `msg="position stored"` or `msg="position published"`. The same pattern is used in Cloud Logging, in KQL and in CloudWatch Logs Insights; CloudWatch metric filters have the same terms as wildcards.

GCP policies are named `<prefix> <title>`, carry the label `iss-prefix`, close by themselves 30 min after the condition clears, and their email has the subject `[<prefix>] <title>` and what to check. Azure alerts are named `<prefix>-<key with dashes>` (for example `iss-positions-stalled`), are evaluated every minute, resolve by themselves and carry the tag `iss-prefix`; severity CRITICAL is Sev1, WARNING Sev2. CloudWatch alarms have the same names (`iss-positions-stalled`, `iss-pod-restarts-history`), mail both the alarm and the recovery, and have no severity. A CloudWatch restart alarm compares the highest and lowest restart count of a workload in the window, so replacing a pod that had restarted often can fire it once.

## 3. Dashboards

`terraform -chdir=infra output -json monitoring_dashboard_url` prints `{"gcp": …, "azure": …, "aws": …}` (`null` where there is none).

GCP `<prefix> overview`, rows that exist:

1. Open incidents.
2. GKE: requests per second by status class, request time p95, positions per second (`stored`, `published`), error lines per second by container.
3. GKE: node CPU and memory as share of allocatable, node ephemeral storage used.
4. VMs (`ops_agent`): CPU, memory and root disk over time. CPU comes from the Ops Agent (0-100 % of what the VM sees); disk shows only the root file system.
5. Cloud SQL disk (gauge), CPU, connections (mode `cloudsql`); Cloud SQL reports fractions, the dashboard shows percent, alert thresholds stay fractions.

Azure: the workbook `<prefix> overview` (Azure Monitor → Workbooks, or the link above). **Period** at the top (default: the last hour) applies to everything below it:

1. Status tiles: last position, requests, 5xx share, response time p95, pod restarts, error lines. Each is marked `ok`, `check` or `problem` (`info`: nothing to judge). Data reaches Log Analytics with a delay of a few minutes, so "Last position: 2 min ago" is normal; `check` starts after 5 minutes, `problem` after 10.
2. Requests by status class; response time p50 and p95.
3. Positions per minute, `published` by the fetcher and `stored` by history (about 4 with `FETCHER_POLL_INTERVAL` 15s; `stored` below `published` means the queue grows); position delay: seconds from the time the ISS API gives a position to its row in Postgres.
4. Pods seen in the last 15 minutes: status, restarts since the pod started, CPU in percent of the node, memory in percent of the pod's limit.
5. Pod memory in percent of its limit (at 100 % the pod is killed); node CPU and memory in percent of the node.
6. The last 50 errors and warnings with their text (a failing ISS API is logged as a warning).

Percent charts have a fixed axis from 0 to 100. Pod CPU is a share of the whole node because the pods have no CPU limit; a few tenths of a percent is normal.

AWS: the CloudWatch dashboard `<prefix>-overview`; the period at the top applies to everything:

1. State of all alarms.
2. Requests, 5xx share, error lines, positions stored, each for the chosen period.
3. Requests by status class; response time p50 and p95 (Logs Insights over the nginx access log).
4. Positions per minute (published, stored); container restarts per workload since the pod started.
5. Pod memory in percent of its limit, pod CPU in percent of the node.
6. Node CPU, memory and disk in percent of the node.
7. The last 50 errors and warnings.

Changes made in the console are overwritten by the next `apply`; change `infra/modules/monitoring/gcp/modules/dashboard/main.tf`, `infra/modules/monitoring/azure/workbook.tf` or `infra/modules/monitoring/aws/dashboard.tf` instead.

## 4. Testing an alert

- `history_unreachable` (GKE, AKS, EKS): `kubectl -n iss scale deploy/history --replicas=0`, open the site and reload it a few times (at least 3 failed answers), wait for the email, then `kubectl -n iss scale deploy/history --replicas=1`. `positions_stalled` follows after its window.
- `agent_missing`: `gcloud compute instances stop <prefix>-k3s3 --zone <zone>`; the email arrives after `duration_s`; start the VM again.
- GCP: **Monitoring → Alerting**; Azure: **Monitor → Alerts**; AWS: **CloudWatch → Alarms** show the incidents; they close by themselves once the condition clears.

## 5. Cost and turning it off

- Cloud Logging ingestion has a free allotment per project per month (50 GiB at the time of writing); the `iss` pods and syslog of a few VMs are far less. GKE system metrics are free; log-based metrics and Ops Agent metrics are chargeable with a free allotment.
- Azure Log Analytics is billed per GB ingested (about $2–3 at the time of writing) with 31 days of retention included; only namespace `iss` is collected. Log alerts are billed per rule and evaluation frequency, metric alerts per time series; check the current Azure Monitor pricing page.
- CloudWatch bills enhanced Container Insights per observation, logs per GB, custom metrics (6 metric filters), alarms (12 with the defaults) and dashboards beyond the free allotment; Logs Insights widgets are billed per GB scanned on every refresh. Check the current CloudWatch pricing page.
- Turning off: `"cluster": false` and `terraform -chdir=infra apply` deletes the cluster alerts, the workspace, the data collection rule and `oms_agent` (AKS is updated in place), on EKS the add-on, log groups, alarms and dashboard. `"ops_agent": false`, `apply`, then `ansible-playbook ansible/playbooks/site.yml` removes the VM agent and its alerts.
