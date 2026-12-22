# GKE: zonal, private (nodes and API endpoint), VPC-native, Dataplane V2 (Cilium).
# The default node pool is removed: every pool is its own resource (node_pools in
# config.json), so a pool can change or be replaced without touching the cluster.
resource "google_container_cluster" "main" {
  name       = "${var.cluster.name}-gke"
  project    = var.project_id
  location   = var.zone
  network    = var.network_id
  subnetwork = var.subnet_id

  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = var.cluster.deletion_protection

  min_master_version = var.cluster.version
  release_channel {
    channel = "REGULAR"
  }

  networking_mode   = "VPC_NATIVE"
  datapath_provider = "ADVANCED_DATAPATH"
  ip_allocation_policy {
    cluster_secondary_range_name  = var.range_names.pods
    services_secondary_range_name = var.range_names.services
  }

  # No public endpoint: the API answers inside the VPC only, to the node subnet
  # (the bastion, and operators routed through it).
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = true
    # The control plane's own /28 (kubernetes.managed.control_plane_cidr), peered into the VPC.
    master_ipv4_cidr_block = var.cluster.control_plane_cidr
  }
  master_authorized_networks_config {
    cidr_blocks {
      cidr_block   = var.subnet_cidr
      display_name = "node-subnet-and-bastion"
    }
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # Cloud Logging and Monitoring for the cluster and its pods (pods, deployments,
  # statefulsets), plus Managed Service for Prometheus.
  logging_config {
    enable_components = ["SYSTEM_COMPONENTS", "WORKLOADS"]
  }
  monitoring_config {
    # In the order the API returns them, or every plan shows a change.
    enable_components = ["SYSTEM_COMPONENTS", "POD", "DAEMONSET", "DEPLOYMENT", "STATEFULSET"]
    managed_prometheus {
      enabled = true
    }
  }

  dynamic "maintenance_policy" {
    for_each = var.cluster.maintenance_window == null ? [] : [var.cluster.maintenance_window]
    content {
      recurring_window {
        start_time = "2026-01-01T${maintenance_policy.value.start_utc}:00Z"
        end_time   = timeadd("2026-01-01T${maintenance_policy.value.start_utc}:00Z", "${maintenance_policy.value.duration_hours}h")
        recurrence = "FREQ=WEEKLY;BYDAY=${join(",", [for day in maintenance_policy.value.days : local.days[day]])}"
      }
    }
  }
}

# The nodes' own identity: logs, metrics and image pulls only.
resource "google_service_account" "node" {
  project      = var.project_id
  account_id   = "${var.cluster.name}-gke-node"
  display_name = "GKE node ${var.cluster.name}"
}

resource "google_project_iam_member" "node" {
  for_each = local.node_roles
  project  = var.project_id
  role     = each.value
  member   = google_service_account.node.member
}

resource "google_artifact_registry_repository_iam_member" "node_reader" {
  project    = var.project_id
  location   = var.repository.location
  repository = var.repository.name
  role       = "roles/artifactregistry.reader"
  member     = google_service_account.node.member
}

resource "google_container_node_pool" "pool" {
  for_each = var.cluster.node_pools

  name           = each.key
  project        = var.project_id
  location       = var.zone
  cluster        = google_container_cluster.main.name
  node_count     = each.value.count
  node_locations = each.value.zones == null ? null : [for zone in each.value.zones : length(zone) == 1 ? "${substr(var.zone, 0, length(var.zone) - 1)}${zone}" : zone]

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    machine_type    = each.value.machine_type
    disk_type       = each.value.disk.type
    disk_size_gb    = each.value.disk.size_gb
    service_account = google_service_account.node.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    labels          = { pool = each.key }

    # Pods see the GKE metadata server, so they get the workload identity, never the node's.
    workload_metadata_config {
      mode = "GKE_METADATA"
    }
    shielded_instance_config {
      enable_secure_boot = true
    }
  }
  # GKE adds its own label (goog-gke-node-pool-provisioning-model); we set none.
  lifecycle {
    ignore_changes = [node_config[0].resource_labels]
  }
}

# The pods' identity (Workload Identity): the permissions and secrets of
# kubernetes.node_access, for the application and External Secrets.
resource "google_service_account" "workload" {
  project      = var.project_id
  account_id   = "${var.cluster.name}-workload"
  display_name = "GKE workloads ${var.cluster.name}"
}

resource "google_project_iam_member" "workload" {
  for_each = toset([for word in var.cluster.node_access.permissions : local.workload_roles[word] if contains(keys(local.workload_roles), word)])
  project  = var.project_id
  role     = each.value
  member   = google_service_account.workload.member
}

resource "google_secret_manager_secret_iam_member" "workload" {
  for_each  = var.cluster.node_access.secrets
  project   = var.project_id
  secret_id = var.secret_ids[each.key]
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.workload.member
}

resource "google_service_account_iam_member" "workload_identity" {
  for_each           = toset(local.workload_service_accounts)
  service_account_id = google_service_account.workload.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${each.value}]"
  # The identity pool <project>.svc.id.goog exists only once a cluster has Workload Identity.
  depends_on = [google_container_cluster.main]
}
