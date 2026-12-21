# Monitoring of the cluster

Metrics and logs of the pods, for every engine (k3s, GKE, AKS), installed by `ansible-playbook ian.main.site --tags helm` like the
rest of the platform. Tested on GKE only.

| Release (namespace `monitoring`) | Chart | What |
|---|---|---|
| `kps` | kube-prometheus-stack | Prometheus, Grafana, kube-state-metrics, node-exporter, the built-in dashboards |
| `loki` | loki | the logs, one pod |
| `alloy` | alloy | sends the logs of every pod to Loki |

Keep the release names: the Services `kps-grafana` and `loki-gateway` are named after them, and the values here point to them.

## What is here

- `values/<chart>.yaml`: values of each release. The entry of the release in `config.json` `kubernetes.helm_charts` points to its file
  with `values_file` (relative to the root of the repository); `values` of that entry go over the file. Edit, then `--tags helm`.
- `dashboards/<name>.json`: Grafana dashboards. Each becomes the ConfigMap `dashboard-<name>` in `monitoring`, labelled
  `grafana_dashboard: "1"`; the sidecar of Grafana loads it.

Nothing keeps data on a disk: Prometheus keeps 1 day in an emptyDir, Loki 24 h in an emptyDir. A restarted pod starts empty.

## Grafana

Not published: open it over Tailscale from your machine.

```bash
kubectl -n monitoring get secret kps-grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo   # user admin
kubectl -n monitoring port-forward svc/kps-grafana 3000:80                                             # http://localhost:3000
```

## Adding a dashboard

1. Build it in Grafana. Data sources: Prometheus (uid `prometheus`) and Loki (uid `loki`).
2. Export it as JSON in the classic format: the switch of the v2 resource format (`apiVersion: dashboard.grafana.app/v2`, Grafana 13)
   off, the sidecar does not take it; the switch "export for sharing externally" off too, it puts `${DS_...}` in the queries.
3. In the JSON: `"id": null`, a stable `uid`, data sources by uid as in step 1 (no `${DS_...}`, no `__inputs`).
4. Save it as `dashboards/<name>.json`, then `ansible-playbook ian.main.site --tags platform`.

Grafana does not save changes of these dashboards in the UI (only as a copy): change it in the UI, export it again and replace the
file. A file removed from `dashboards/` leaves its ConfigMap in the cluster: `kubectl -n monitoring delete configmap dashboard-<name>`.

## Upgrades and removal

- Helm does not upgrade the CRDs of kube-prometheus-stack (`*.monitoring.coreos.com`). With a new chart version apply them first:

  ```bash
  helm show crds kube-prometheus-stack --repo https://prometheus-community.github.io/helm-charts --version <version> \
    | kubectl apply --server-side -f -
  ```

- Removing an entry from `kubernetes.helm_charts` does not remove the release: `helm -n monitoring uninstall <release>`.
  `helm uninstall kps` leaves the Service `kps-kube-prometheus-stack-kubelet` in `kube-system`, and the CRDs: delete them by hand.
