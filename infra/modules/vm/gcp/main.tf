locals {
  name   = "${var.config.prefix}-${var.name}"
  labels = { app = var.config.prefix, vm = var.name, managed-by = "terraform" }

  internal_ip = var.vm.ip_index == null ? null : cidrhost(var.subnet_cidr, var.vm.ip_index)

  bastion_user_data = templatefile("${path.module}/bastion.cloud-init.yaml.tftpl", {
    prefix           = var.config.prefix
    ssh_port         = var.config.ssh.bastion_port
    host_key_secret  = "${var.config.prefix}-ssh-host-key"
    tailscale_secret = "${var.config.prefix}-tailscale-auth-key"
    subnet           = var.subnet_cidr
    hostname         = "${var.config.prefix}-bastion-gcp"
    project          = data.google_client_config.current.project
  })
}

data "google_client_config" "current" {}

resource "google_service_account" "vm" {
  account_id   = local.name
  display_name = "VM ${local.name}"
}

resource "google_project_iam_member" "role" {
  for_each = toset(var.vm.roles)
  project  = data.google_client_config.current.project
  role     = each.key
  member   = "serviceAccount:${google_service_account.vm.email}"
}

resource "google_secret_manager_secret_iam_member" "reader" {
  for_each  = var.secret_ids
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.vm.email}"
}

resource "google_project_iam_member" "gke_node" {
  count   = var.cluster == null ? 0 : 1
  project = data.google_client_config.current.project
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.vm.email}"
}

resource "google_container_node_pool" "node" {
  count      = var.cluster == null ? 0 : 1
  name       = local.name
  cluster    = var.cluster
  location   = var.zone
  node_count = 1

  node_config {
    machine_type    = var.vm.size
    disk_type       = var.vm.disk_type
    disk_size_gb    = var.vm.disk_gb
    service_account = google_service_account.vm.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    tags            = var.firewall
    labels          = { vm = var.name }
  }

  depends_on = [google_project_iam_member.gke_node, google_secret_manager_secret_iam_member.reader]
}

resource "google_compute_address" "internal" {
  count        = var.cluster == null ? 1 : 0
  name         = "${local.name}-internal"
  region       = var.region
  subnetwork   = var.subnet_id
  address_type = "INTERNAL"
  address      = local.internal_ip
}

resource "terraform_data" "bastion_user_data" {
  input = var.vm.bastion ? local.bastion_user_data : null
}

resource "google_compute_instance" "vm" {
  count        = var.cluster == null ? 1 : 0
  name         = local.name
  zone         = var.zone
  machine_type = var.vm.size
  tags         = var.firewall
  labels       = local.labels

  boot_disk {
    initialize_params {
      image = var.vm.image
      type  = var.vm.disk_type
      size  = var.vm.disk_gb
    }
  }

  network_interface {
    subnetwork = var.subnet_id
    network_ip = google_compute_address.internal[0].address

    dynamic "access_config" {
      for_each = var.vm.bastion ? [1] : []
      content {}
    }
  }

  metadata = merge(
    {
      block-project-ssh-keys = "true"
      enable-oslogin         = "FALSE"
      ssh-keys               = "${var.config.ssh.user}:${var.ssh_key}"
    },
    var.vm.bastion ? { user-data = local.bastion_user_data } : {},
  )

  service_account {
    email  = google_service_account.vm.email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot = true
  }

  can_ip_forward = var.vm.bastion

  allow_stopping_for_update = true

  depends_on = [google_secret_manager_secret_iam_member.reader]

  lifecycle {
    replace_triggered_by = [terraform_data.bastion_user_data]
  }
}

resource "google_compute_route" "to_peer" {
  for_each          = var.vm.bastion ? toset(var.peer_cidrs) : toset([])
  name              = "${var.config.prefix}-to-${replace(replace(each.key, ".", "-"), "/", "-")}"
  network           = var.network_id
  dest_range        = each.key
  next_hop_instance = google_compute_instance.vm[0].self_link
  priority          = 1000
}
