# The cluster from the top-level "kubernetes" block. engine "k3s" builds it from
# VMs generated here (counts, not hand-written instances); engine "managed" asks
# the cloud for GKE, AKS or EKS (modules/kubernetes-cluster) and creates no VMs.
locals {
  kubernetes = try(local.configuration.kubernetes, null)
  engine     = try(local.kubernetes.engine, null)
  # The cloud that holds the cluster, whatever the engine.
  kubernetes_cloud = try(local.kubernetes.cloud, null)
  k3s              = local.engine == "k3s" ? local.kubernetes.k3s : null

  # Every pod of the cluster gets the same permissions and service secrets
  # (one node identity on K3s, one workload identity on a managed cluster).
  kubernetes_node_access = {
    permissions = toset(try(local.kubernetes.node_access.permissions, []))
    secrets     = toset(try(local.kubernetes.node_access.secrets, []))
  }

  # K3s node sets -> instances k3s-server-1..n and k3s-worker-1..n. ip_index is
  # the address of the first node; the next nodes take the following ones.
  k3s_node_sets = local.k3s == null ? {} : {
    server = { spec = local.k3s.servers, role = "k3s-server", group = "k3s_servers" }
    worker = { spec = local.k3s.workers, role = "k3s-worker", group = "k3s_workers" }
  }
  k3s_instances = merge([for kind, set in local.k3s_node_sets : {
    for index in range(set.spec.count) : "k3s-${kind}-${index + 1}" => merge(
      { for field, value in set.spec : field => value if !contains(["count", "ip_index"], field) },
      {
        cloud       = local.kubernetes_cloud
        role        = set.role
        groups      = [set.group]
        public_ip   = false
        permissions = try(local.kubernetes.node_access.permissions, [])
        secrets     = try(local.kubernetes.node_access.secrets, [])
      },
      try(set.spec.ip_index, null) == null ? {} : { ip_index = set.spec.ip_index + index }
    )
  }]...)

  # Ports of the cluster join the shared port names, so flows can use them.
  ports = merge(local.configuration.ports, try(local.k3s.ports, {}))

  # K3s traffic between the nodes, only in the cluster's cloud.
  k3s_flows = [for flow in [
    { name = "k3s-api", from = ["k3s-server", "k3s-worker", "bastion"], to = ["k3s-server"], port_keys = ["k3s_api"], protocol = "tcp" },
    { name = "k3s-etcd", from = ["k3s-server"], to = ["k3s-server"], port_keys = ["etcd_client", "etcd_peer"], protocol = "tcp" },
    { name = "k3s-kubelet", from = ["k3s-server", "k3s-worker"], to = ["k3s-server", "k3s-worker"], port_keys = ["kubelet"], protocol = "tcp" },
    { name = "k3s-flannel", from = ["k3s-server", "k3s-worker"], to = ["k3s-server", "k3s-worker"], port_keys = ["flannel_vxlan"], protocol = "udp" },
  ] : flow if local.k3s != null]

  # One stable private address in front of the K3s API servers.
  k3s_api_load_balancer = try(local.k3s.api_load_balancer, null) == null ? {} : {
    "k3s-api" = {
      ip_index      = local.k3s.api_load_balancer.ip_index
      port_key      = "k3s_api"
      backend_group = "k3s_servers"
      target_tag    = "k3s-server-service"
    }
  }
  gcp_internal_load_balancers = merge(try(local.configuration.clouds.gcp.internal_load_balancers, {}), local.k3s_api_load_balancer)

  # A managed cluster, with the size and disk words of its pools translated.
  managed_compute = try(local.configuration.clouds[local.kubernetes_cloud].compute, {})
  managed_cluster = local.engine != "managed" ? null : merge(local.kubernetes.managed, {
    # Cluster name: kubernetes.managed.name, else the cloud's name (AWS, Azure), else datamonitor.
    name         = coalesce(try(local.kubernetes.managed.name, null), try(local.configuration.clouds[local.kubernetes_cloud].name, null), "datamonitor")
    cloud        = local.kubernetes_cloud
    namespace    = local.kubernetes.namespace
    pod_cidr     = local.kubernetes.pod_cidr
    service_cidr = local.kubernetes.service_cidr
    node_access  = local.kubernetes_node_access
    node_pools = { for name, pool in local.kubernetes.managed.node_pools : name => merge(pool, {
      machine_type = try(local.managed_compute.sizes[pool.size], "INVALID")
      system       = try(pool.system, false)
      zones        = try(pool.zones, null)
      disk = {
        size_gb = try(pool.disk.size_gb, 30)
        type    = try(local.managed_compute.disk_types[try(pool.disk.type, "standard")], "INVALID")
      }
    }) }
  })
}
