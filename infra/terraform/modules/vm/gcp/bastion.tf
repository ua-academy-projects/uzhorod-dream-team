locals {
  bastion_name = "${var.cfg.name_prefix}-bastion"
  bastion_user_data = templatefile("${path.module}/../templates/bastion.cloud-config.tftpl", {
    install_cli   = file("${path.module}/scripts/install-cli.sh")
    read_auth_key = file("${path.module}/scripts/read-auth-key.sh")
    bastion       = file("${path.module}/../scripts/bastion.sh")
    environment = {
      PROJECT_ID       = var.cfg.gcp.project_id
      AUTH_KEY_SECRET  = var.cfg.tailscale.auth_key_secret
      ROUTER_TAG       = var.cfg.tailscale.router_tag
      ROUTER_HOSTNAME  = "${var.cfg.name_prefix}-gcp-router"
      ADVERTISE_ROUTES = join(",", sort([for subnet in var.cfg.network.subnets.gcp : subnet.cidr]))
      PERMIT_OPEN      = join(" ", sort([for vm in values(var.vms) : "${vm.private_ip}:22"]))
    }
  })
}

resource "google_service_account" "bastion" {
  project      = var.cfg.gcp.project_id
  account_id   = local.bastion_name
  display_name = "Kyiv Air Bastion"
}

resource "google_compute_instance" "bastion" {
  project                   = var.cfg.gcp.project_id
  name                      = local.bastion_name
  zone                      = local.zone
  machine_type              = local.mappings.vm_sizes[var.bastion.size]
  tags                      = ["bastion"]
  can_ip_forward            = true
  allow_stopping_for_update = true

  boot_disk {
    auto_delete = true
    initialize_params {
      image = local.mappings.images[var.bastion.boot_disk.image]
      size  = var.bastion.boot_disk.size_gb
      type  = local.mappings.disk_types[var.bastion.boot_disk.type]
    }
  }

  network_interface {
    subnetwork = var.network.subnet_ids[var.bastion.subnet]
    network_ip = var.network.bastion_private_ip

    access_config {
      network_tier = var.cfg.gcp.network_tier
    }
  }

  service_account {
    email  = google_service_account.bastion.email
    scopes = ["cloud-platform"]
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    user-data              = local.bastion_user_data
  }

  depends_on = [google_secret_manager_secret_iam_member.tailscale_auth_key, google_secret_manager_secret_version.tailscale_auth_key]
}
