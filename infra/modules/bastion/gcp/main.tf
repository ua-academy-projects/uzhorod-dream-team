locals {
  name = "${var.name_prefix}-gcp-jump"
}

resource "google_compute_address" "external" {
  name         = "${local.name}-external"
  region       = var.region
  address_type = "EXTERNAL"
  network_tier = "PREMIUM"
}

resource "google_compute_instance" "bastion" {
  name                      = local.name
  machine_type              = var.spec.machine_type
  zone                      = var.zone
  tags                      = ["jump", "bastion"]
  can_ip_forward            = true
  allow_stopping_for_update = true

  labels = {
    iss-prefix = var.name_prefix
    iss-key    = "jump"
    iss-role   = "bastion"
  }

  boot_disk {
    auto_delete = true

    initialize_params {
      image = var.spec.image
      size  = var.spec.disk_gb
      type  = var.spec.disk_type
    }
  }

  network_interface {
    subnetwork = var.subnetwork_id
    network_ip = var.spec.ip

    access_config {
      nat_ip       = google_compute_address.external.address
      network_tier = "PREMIUM"
    }
  }

  metadata = {
    enable-oslogin         = "FALSE"
    block-project-ssh-keys = "TRUE"
    user-data              = var.user_data
  }

  dynamic "service_account" {
    for_each = var.service_account == null ? [] : [var.service_account]

    content {
      email  = service_account.value
      scopes = ["https://www.googleapis.com/auth/cloud-platform"]
    }
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  lifecycle {
    ignore_changes = [
      metadata["ssh-keys"],
      boot_disk[0].initialize_params[0].image,
    ]
  }
}

resource "google_compute_route" "to_peer" {
  for_each = toset(var.routed_cidrs)

  name              = "${var.name_prefix}-to-${replace(replace(each.value, ".", "-"), "/", "-")}"
  network           = var.network_id
  dest_range        = each.value
  next_hop_instance = google_compute_instance.bastion.self_link
  priority          = 900
}

resource "google_compute_network_peering_routes_config" "psa" {
  count = var.psa ? 1 : 0

  peering              = var.psa_peering
  network              = var.network_name
  import_custom_routes = false
  export_custom_routes = true
}
