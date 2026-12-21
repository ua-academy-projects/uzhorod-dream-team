# `modules/kubernetes-cluster`

The managed Kubernetes cluster of `config.json` `kubernetes.managed`, in the
cloud of `kubernetes.cloud`: one child per cloud (`gcp` GKE, `azure` AKS, `aws`
EKS); the root passes only that cloud's input, the others are `null`.

Common to every cloud:

- the API is private, reached from the cloud's network (the bastion);
- no default node pool: each `node_pools` entry is its own pool resource, with
  the size and disk words translated by `vm-config` and an explicit disk size;
- the cluster version is pinned to a minor (`version`), patches come from the
  provider's channel inside `maintenance_window`;
- cluster logs and metrics go to the cloud's own monitoring (alerts:
  `modules/kubernetes-monitoring`).

| Cloud | Names | Notes |
|---|---|---|
| GKE | `<name>-gke`, node SA `<name>-gke-node`, workload SA `<name>-workload` | Zonal, private nodes and endpoint, subnet as the only authorized network, Dataplane V2, Workload Identity for `<namespace>/<namespace>` and `external-secrets/external-secrets`. Secondary ranges `<subnet>-pods`/`-services` come from `network/gcp`. |
| AKS | `<name>-aks`, identities `<name>-aks-control-plane`/`-kubelet`, workspace `<name>-aks-logs` | Free tier, private with public FQDN, Azure CNI overlay + Cilium, OIDC and workload identity, `AcrPull` for the kubelet, Container Insights. The `system: true` pool is the cluster's default pool (AKS requires one); others are user pools. Subnet `aks_subnet` from `network/azure`. |
| EKS | `<name>-eks`, roles `<name>-eks-cluster`/`-node` | Private endpoint only, API access entries, control-plane logs, add-ons VPC CNI, kube-proxy, CoreDNS, Pod Identity agent, CloudWatch observability. The AWS bastion may reach 443 when it exists. |

## Usage

As called from `infra/main.tf` (abridged):

```hcl
module "kubernetes_cluster" {
  source = "./modules/kubernetes-cluster"
  gcp   = local.managed_cloud == "gcp" ? { cluster = local.managed_cluster, project_id = ..., subnet_id = ..., range_names = ... } : null
  azure = local.managed_cloud == "azure" ? { cluster = local.managed_cluster, subnet_id = module.network.azure.aks_subnet_id, ... } : null
  aws   = local.managed_cloud == "aws" ? { cluster = local.managed_cluster, subnet_ids = [...], bastion = {...} } : null
}
```

`cluster` is `module.vm_config.managed_cluster`: the `managed` block with the
name, namespace, ranges, node access and translated pools.

## Outputs

| Name | Description |
|---|---|
| `cluster` | `cloud`, `name`, `location`, private `endpoint`, `workload_service_account` (GKE), `resource_group` (AKS), or null. Read by `ansible/playbooks/cluster-client.yaml`. |
| `azure_cluster_id` | AKS resource ID, for alerts. |
| `azure_log_analytics_workspace_id` | Container Insights workspace, for the restart alert. |
