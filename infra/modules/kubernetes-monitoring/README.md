# `modules/kubernetes-monitoring`

Alerts on the managed cluster, from `monitoring.json` `kubernetes`, one child
per cloud. Every alert covers the namespaces Data Monitor owns (the application
and the add-ons) and is grouped by **namespace and container** or by the whole
node set, never by pod name: pod names change on each rollout, so per-pod series
would multiply and their alerts would never close. A value must stay above its
threshold for `window_minutes` before an e-mail goes out.

| Alert | GKE (Cloud Monitoring) | AKS (Azure Monitor) | EKS (CloudWatch) |
|---|---|---|---|
| Container CPU at its limit | `container/cpu/limit_utilization` | — | `pod_cpu_utilization_over_pod_limit` per namespace |
| Container memory near its limit | `container/memory/limit_utilization` | — | `pod_memory_utilization_over_pod_limit` per namespace |
| Containers restarting | `container/restart_count` | Log query on `KubePodInventory` | — |
| Pods Pending/Failed | — | `kube_pod_status_phase` per namespace | — |
| Node CPU / memory | `node/*/allocatable_utilization` | `node_cpu_usage_percentage`, `node_memory_working_set_percentage` | `node_cpu_utilization`, `node_memory_utilization` |

E-mail (`monitoring.json` `notification.email`): its own channel in each cloud,
so the cluster alerts do not depend on the VM monitoring: a GCP notification
channel `<cluster> alerts`, an Azure action group `<cluster>-alerts`, an AWS SNS
topic `<cluster>-alerts` (confirm the subscription e-mail once).

## Inputs

| Name | Description |
|---|---|
| `cluster` | Real cluster name and the namespaces to watch. |
| `alerts` | `monitoring.json` `kubernetes`. |
| `gcp` / `azure` / `aws` | The cluster's cloud only; the others are `null`. |

## Outputs

| Name | Description |
|---|---|
| `alert_names` | Names of the alerts created. |
