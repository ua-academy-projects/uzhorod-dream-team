locals {
  name = "${var.name_prefix}-${var.key}"
}

resource "google_compute_instance" "vm" {
  name                      = local.name
  machine_type              = var.spec.machine_type
  zone                      = var.zone
  tags                      = [var.key, "internal", "k3s", "k3s-${var.spec.role}"]
  allow_stopping_for_update = true

  labels = {
    iss-prefix = var.name_prefix
    iss-key    = var.key
    iss-role   = { server = "k3s", agent = "k3s-agent" }[var.spec.role]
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
