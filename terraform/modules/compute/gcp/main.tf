locals {
  config = var.config.compute
  instances = {
    for key, vm in local.config.instances : key => merge(vm, {
      machine_type           = coalesce(vm.machine_type, local.config.defaults.machine_type)
      public_ip              = coalesce(vm.public_ip, local.config.defaults.public_ip)
      attach_service_account = coalesce(vm.attach_service_account, local.config.defaults.attach_service_account)
      zone                   = coalesce(vm.zone, var.config.zone)
      region                 = coalesce(vm.region, var.config.region)
      boot_disk = {
        image   = coalesce(vm.boot_disk.image, local.config.defaults.boot_disk.image)
        size_gb = coalesce(vm.boot_disk.size_gb, local.config.defaults.boot_disk.size_gb)
        type    = coalesce(vm.boot_disk.type, local.config.defaults.boot_disk.type)
      }
    }) if key != "bastion" && (!local.config.filter_unused_postgres || key != "postgres" || var.config.database.provider != "cloud_sql" || var.config.application.app_backend != "postgres")
  }
  data_disks = merge({}, [for vm_key, vm in local.instances : {
    for disk_key, disk in vm.data_disks : "${vm_key}/${disk_key}" => merge(disk, {
      vm_key = vm_key
      name   = "${vm.name}-${disk_key}"
      zone   = vm.zone
    })
  }]...)
}

resource "google_service_account" "bastion_router" {
  count        = var.router_enabled ? 1 : 0
  project      = var.config.project_id
  account_id   = "${var.config.network.name}-router"
  display_name = "${var.config.network.name} intercloud router"
}

data "google_secret_manager_secret" "bastion_router_auth" {
  count     = var.router_enabled ? 1 : 0
  project   = var.config.project_id
  secret_id = var.router_secret_id
}

resource "google_secret_manager_secret_iam_member" "bastion_router" {
  count     = var.router_enabled ? 1 : 0
  project   = var.config.project_id
  secret_id = data.google_secret_manager_secret.bastion_router_auth[0].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.bastion_router[0].email}"
}

resource "google_compute_address" "static_public_ips" {
  for_each = { for key, vm in local.instances : key => vm if vm.static_public_ip }

  name         = "${each.value.name}-ip"
  project      = var.config.project_id
  region       = each.value.region
  address_type = "EXTERNAL"
  network_tier = "PREMIUM"
}

resource "google_compute_instance" "instances" {
  for_each = local.instances

  name                      = each.value.name
  project                   = var.config.project_id
  zone                      = each.value.zone
  machine_type              = each.value.machine_type
  allow_stopping_for_update = true
  tags                      = each.value.tags

  boot_disk {
    initialize_params {
      image = each.value.boot_disk.image
      size  = each.value.boot_disk.size_gb
      type  = each.value.boot_disk.type
    }
  }

  dynamic "attached_disk" {
    for_each = { for key, disk in local.data_disks : key => disk if disk.vm_key == each.key }
    content {
      source      = google_compute_disk.data[attached_disk.key].self_link
      device_name = attached_disk.value.name
    }
  }

  network_interface {
    subnetwork = var.subnet_id
    network_ip = each.value.network_ip

    dynamic "access_config" {
      for_each = each.value.public_ip ? [true] : []
      content {
        nat_ip       = each.value.static_public_ip ? google_compute_address.static_public_ips[each.key].address : null
        network_tier = "PREMIUM"
      }
    }
  }

  dynamic "service_account" {
    for_each = each.value.attach_service_account ? [var.service_account_emails[each.key]] : []
    content {
      email  = service_account.value
      scopes = ["https://www.googleapis.com/auth/cloud-platform"]
    }
  }

  metadata = each.value.startup.type == "bastion" ? {
    startup-script = templatefile("${path.module}/scripts/bastion.sh.tftpl", {
      ssh_port       = each.value.startup.ssh_port
      router_enabled = var.router_enabled
      project_id     = var.config.project_id
      secret_id      = var.router_secret_id
      hostname       = "${var.config.network.name}-gcp-router"
      network_cidr   = var.network_cidr
    })
  } : {}

  lifecycle {
    # Boot disks still contain application data; replacement needs explicit review.
    prevent_destroy = true
    ignore_changes  = [metadata["ssh-keys"]]
  }
}

resource "google_compute_instance" "bastion" {
  count                     = try(var.config.compute.bastion, null) == null ? 0 : 1
  name                      = var.config.compute.bastion.name
  project                   = var.config.project_id
  zone                      = var.config.compute.bastion.zone
  machine_type              = var.config.compute.bastion.machine_type
  can_ip_forward            = var.router_enabled
  allow_stopping_for_update = true
  tags                      = var.config.compute.bastion.tags

  boot_disk {
    initialize_params {
      image = var.config.compute.defaults.boot_disk.image
      size  = var.config.compute.bastion.boot_disk.size_gb
      type  = var.config.compute.bastion.boot_disk.type
    }
  }

  network_interface {
    subnetwork = var.subnet_id
    network_ip = var.config.compute.bastion.network_ip
  }

  dynamic "service_account" {
    for_each = var.router_enabled ? [google_service_account.bastion_router[0].email] : []
    content {
      email  = service_account.value
      scopes = ["https://www.googleapis.com/auth/cloud-platform"]
    }
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    startup-script = templatefile("${path.module}/scripts/bastion.sh.tftpl", {
      ssh_port       = var.config.compute.bastion.startup.ssh_port
      router_enabled = var.router_enabled
      project_id     = var.config.project_id
      secret_id      = var.router_secret_id
      hostname       = "${var.config.network.name}-gcp-router"
      network_cidr   = var.network_cidr
    })
  }

  depends_on = [google_secret_manager_secret_iam_member.bastion_router]
}

# Separate persistent disks survive instance removal and require explicit review
# before destruction. No filesystem formatting or mounting is performed here.
resource "google_compute_disk" "data" {
  for_each = local.data_disks
  project  = var.config.project_id
  name     = each.value.name
  zone     = each.value.zone
  type     = each.value.type
  size     = each.value.size_gb
  lifecycle { prevent_destroy = true }
}
