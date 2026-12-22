# GKE: a regional, VPC-native cluster with private nodes. The API has a private address only, in the private subnet: the bastion
# advertises that range in the tailnet and source-NATs the clients, so it is the only one in the authorized networks (the nodes
# and the pods always have access).

locals {
  oauth_scopes = ["https://www.googleapis.com/auth/cloud-platform"]

  # The maintenance window as GKE takes it: the first occurrence, then weekly on the chosen days. 2024-01-01 is a Monday, so the
  # first occurrence is on the first chosen day. In UTC ("Z") and in the order of the week: GKE returns it as it is given, any
  # other form would be a permanent diff. GKE needs 48 hours of maintenance in any 92 days and counts only windows of 4 hours or
  # more: any window the root lets through is enough.
  weekdays     = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
  window_days  = var.maintenance_window == null ? [] : [for d in local.weekdays : d if contains(var.maintenance_window.days, d)]
  window_start = var.maintenance_window == null ? null : "2024-01-0${index(local.weekdays, local.window_days[0]) + 1}T${var.maintenance_window.start_utc}:00Z"

  # monitoring.cloud.container_metrics = true: the system metrics, kube state (STORAGE ... STATEFULSET, JOBSET) and cAdvisor/Kubelet
  container_metric_components = [
    "SYSTEM_COMPONENTS", "STORAGE", "HPA", "POD", "DAEMONSET", "DEPLOYMENT", "STATEFULSET", "CADVISOR", "KUBELET", "JOBSET",
  ]

  # "<zone>/<machine type>" of the node pools: the size is checked in every zone a pool uses
  node_pool_machines = {
    for m in distinct(flatten([
      for pool in values(var.node_pools) : [
        for zone in pool.zones : { zone = zone, type = pool.machine_type } if zone != null && pool.machine_type != null
      ]
    ])) : "${m.zone}/${m.type}" => m
  }
}

# CPU and memory of the machine types of the node pools, for the check of the cluster
data "google_compute_machine_types" "node_pools" {
  for_each = local.node_pool_machines

  zone   = each.value.zone
  filter = "name = \"${each.value.type}\""
}

# The account of the nodes, one for all the pools: logs and metrics, nothing else. Not in config.json on purpose: the secrets and
# the images are read through Workload Identity Federation, so there is nothing to grant here.
resource "google_service_account" "nodes" {
  project      = var.project_id
  account_id   = "${var.name}-gke-node"
  display_name = "${var.name} GKE nodes"
}

resource "google_project_iam_member" "nodes" {
  project = var.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

# The address of the ingress: the Service of Traefik takes it (ansible role platform), GKE builds the load balancer.
# Not <name>-ingress: that is the address of the load balancer of k3s, and on a change of the engine both exist for a while.
resource "google_compute_address" "ingress" {
  name         = "${var.name}-gke-ingress"
  address_type = "EXTERNAL"
  network_tier = "PREMIUM" # the Service must have the same tier
  region       = var.region
}

resource "google_container_cluster" "main" {
  name     = "${var.name}-gcp"
  location = var.region # the control plane is in several zones; the nodes are where the pools say

  network    = var.network.id
  subnetwork = var.network.subnet_ids["private"]

  # the pools are separate resources: GKE cannot create a cluster without one, it is removed right away
  remove_default_node_pool = true
  initial_node_count       = 1

  # only for that pool (without it: every zone of the region), see ignore_changes
  node_locations = distinct(flatten([for pool in values(var.node_pools) : [for zone in pool.zones : zone if zone != null]]))

  node_config {
    service_account = google_service_account.nodes.email # else GKE takes the default account of Compute Engine
    oauth_scopes    = local.oauth_scopes
    tags            = var.node_tags

    shielded_instance_config {
      enable_secure_boot          = var.secure_boot
      enable_integrity_monitoring = true
    }

    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }

  networking_mode = "VPC_NATIVE"
  ip_allocation_policy {
    cluster_secondary_range_name  = var.network.pods_range_name
    services_secondary_range_name = var.network.services_range_name
  }

  private_cluster_config {
    enable_private_nodes        = true
    enable_private_endpoint     = true
    private_endpoint_subnetwork = var.network.subnet_ids["private"]
  }

  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = false
    }
  }

  master_authorized_networks_config {
    gcp_public_cidrs_access_enabled      = false
    private_endpoint_enforcement_enabled = true

    dynamic "cidr_blocks" {
      for_each = var.authorized_cidrs

      content {
        display_name = cidr_blocks.key
        cidr_block   = cidr_blocks.value
      }
    }
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # config.json monitoring.cloud.container_metrics. true: the paid packages of Cloud Monitoring (kube state, cAdvisor/Kubelet)
  # with the managed collection of Managed Service for Prometheus, what GKE turns on by itself on a new Standard cluster; false:
  # the free system metrics only. Written out, so that a change of the defaults of GKE shows in the plan. Changed in place
  # (DesiredMonitoringConfig). A list, not a set: the order of the components in the order of the enum of the API
  monitoring_config {
    enable_components = var.container_metrics ? local.container_metric_components : ["SYSTEM_COMPONENTS"]

    managed_prometheus {
      enabled = var.container_metrics
    }
  }

  # kubernetes.managed.version = auto: GKE upgrades the control plane and the nodes by itself, in the window
  release_channel {
    channel = "STABLE"
  }

  dynamic "maintenance_policy" {
    for_each = var.maintenance_window != null ? [var.maintenance_window] : []

    content {
      recurring_window {
        start_time = local.window_start
        end_time   = timeadd(local.window_start, "${maintenance_policy.value.duration_hours}h")
        recurrence = "FREQ=WEEKLY;BYDAY=${join(",", [for d in local.window_days : upper(substr(d, 0, 2))])}"
      }
    }
  }

  deletion_protection = var.deletion_protection

  # No resource_labels `project`: GKE copies the labels of the cluster to its VMs, and the Ansible inventory would take the nodes

  lifecycle {
    # only for the default pool, which is gone. A change of node_locations would move the nodes of every pool of the cluster:
    # each pool has its own
    ignore_changes = [node_config, node_locations]

    # the checks of the pools that the pools cannot make: without any pool theirs do not run, and a wrong size must stop the
    # plan before the cluster
    precondition {
      condition     = length(var.node_pools) > 0
      error_message = "kubernetes.managed.node_pools: at least one pool."
    }

    # e2-standard-2 or bigger: GKE reserves about half of the CPU of a shared-core machine
    precondition {
      condition = (
        alltrue([for pool in values(var.node_pools) : pool.machine_type != null])
        && alltrue([
          for key in keys(local.node_pool_machines) : anytrue([
            for t in data.google_compute_machine_types.node_pools[key].machine_types :
            !t.is_shared_cpus && t.guest_cpus >= 2 && t.memory_mb >= 8192
          ])
        ])
      )
      error_message = "kubernetes.managed.node_pools.*.size: a key of providers.gcp.sizes not smaller than e2-standard-2 (2 vCPU, 8 GB, not shared-core), available in every zone of the pool."
    }
  }

  # the address: destroyed after the cluster, until then the load balancer of the ingress holds it. The role: the nodes must not
  # start before their account has it
  depends_on = [google_compute_address.ingress, google_project_iam_member.nodes]
}

resource "google_container_node_pool" "pool" {
  for_each = var.node_pools

  name = each.key
  # id, not name: a replaced cluster replaces its pools
  cluster  = google_container_cluster.main.id
  location = google_container_cluster.main.location

  node_locations = each.value.zones
  node_count     = each.value.nodes_per_zone

  # required by the release channel
  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    machine_type    = each.value.machine_type
    disk_size_gb    = each.value.disk_size_gb
    disk_type       = each.value.disk_type
    service_account = google_service_account.nodes.email
    oauth_scopes    = local.oauth_scopes # the IAM roles of the account are the limit
    tags            = var.node_tags

    shielded_instance_config {
      enable_secure_boot          = var.secure_boot
      enable_integrity_monitoring = true
    }

    # a pod gets the token of its ServiceAccount from the metadata server, not the one of the node
    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }

  lifecycle {
    precondition {
      condition     = length(each.value.zones) > 0 && alltrue([for zone in each.value.zones : zone != null])
      error_message = "kubernetes.managed.node_pools.${each.key}.zones: at least one, each a key of providers.gcp.zones."
    }

    precondition {
      condition     = each.value.disk_type != null
      error_message = "kubernetes.managed.node_pools.${each.key}.disk_type must be a key of providers.gcp.disk_types."
    }

    precondition {
      condition     = try(each.value.nodes_per_zone >= 1 && floor(each.value.nodes_per_zone) == each.value.nodes_per_zone, false)
      error_message = "kubernetes.managed.node_pools.${each.key}.nodes_per_zone: a whole number from 1."
    }
  }
}
