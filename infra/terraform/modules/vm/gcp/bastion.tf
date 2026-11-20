locals {
  bastion_name   = "${var.cfg.vm.name_prefix}-bastion"
  bastion_size   = coalesce(var.cfg.bastion.size, local.gcp_defaults.size, local.defaults.size)
  bastion_subnet = coalesce(var.cfg.bastion.subnet, local.gcp_defaults.subnet, local.defaults.subnet)
  bastion_boot_disk = {
    image   = coalesce(var.cfg.bastion.boot_disk.image, local.gcp_defaults.boot_disk.image, local.defaults.boot_disk.image)
    size_gb = coalesce(var.cfg.bastion.boot_disk.size_gb, local.gcp_defaults.boot_disk.size_gb, local.defaults.boot_disk.size_gb)
    type    = coalesce(var.cfg.bastion.boot_disk.type, local.gcp_defaults.boot_disk.type, local.defaults.boot_disk.type)
  }
  remote_cidrs = merge([
    for provider, subnets in var.cfg.network.subnets : {
      for name, subnet in subnets : "${provider}-${name}" => subnet.cidr
    } if provider != "gcp"
  ]...)

  bastion_startup_script = templatefile("${path.module}/templates/startup.sh.tftpl", {
    script = filebase64("${path.module}/scripts/bastion.sh")
    environment = {
      PROJECT_ID       = var.cfg.gcp.project_id
      AUTH_KEY_SECRET  = var.cfg.tailscale.auth_key_secret
      ROUTER_TAG       = var.cfg.tailscale.router_tag
      ROUTER_HOSTNAME  = "${var.cfg.vm.name_prefix}-gcp-router"
      ADVERTISE_ROUTES = join(",", sort([for subnet in var.cfg.network.subnets.gcp : subnet.cidr]))
      PERMIT_OPEN      = join(" ", sort([for vm in values(local.vms) : "${vm.private_ip}:22"]))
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
  machine_type              = local.mappings.vm_sizes[local.bastion_size]
  tags                      = ["bastion"]
  can_ip_forward            = true
  allow_stopping_for_update = true

  boot_disk {
    auto_delete = true
    initialize_params {
      image = local.mappings.images[local.bastion_boot_disk.image]
      size  = local.bastion_boot_disk.size_gb
      type  = local.mappings.disk_types[local.bastion_boot_disk.type]
    }
  }

  network_interface {
    subnetwork = var.network.subnetwork_ids[local.bastion_subnet]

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
    startup-script         = local.bastion_startup_script
  }

  depends_on = [google_secret_manager_secret_iam_member.tailscale_auth_key]
}
