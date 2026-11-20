resource "google_compute_instance" "vms" {
  for_each = local.vms

  project                   = var.cfg.gcp.project_id
  name                      = "${var.cfg.vm.name_prefix}-${each.key}"
  zone                      = local.zone
  machine_type              = local.mappings.vm_sizes[coalesce(each.value.size, var.cfg.vm.defaults.size)]
  tags                      = each.value.groups
  allow_stopping_for_update = true

  boot_disk {
    auto_delete = true
    initialize_params {
      image = local.mappings.images[coalesce(each.value.boot_disk.image, var.cfg.vm.defaults.boot_disk.image)]
      size  = coalesce(each.value.boot_disk.size_gb, var.cfg.vm.defaults.boot_disk.size_gb)
      type  = local.mappings.disk_types[coalesce(each.value.boot_disk.type, var.cfg.vm.defaults.boot_disk.type)]
    }
  }

  dynamic "attached_disk" {
    for_each = each.value.data_disk == null ? [] : [each.value.data_disk]
    content {
      source      = google_compute_disk.data[each.key].id
      device_name = "${var.cfg.vm.name_prefix}-${attached_disk.value.name}"
      mode        = "READ_WRITE"
    }
  }

  network_interface {
    subnetwork = var.network.subnetwork_ids[coalesce(each.value.subnet, var.cfg.vm.defaults.subnet)]
    network_ip = each.value.private_ip

    dynamic "access_config" {
      for_each = contains(keys(var.network.public_ips), each.key) ? [1] : []
      content {
        nat_ip       = var.network.public_ips[each.key]
        network_tier = var.cfg.gcp.network_tier
      }
    }
  }

  dynamic "service_account" {
    for_each = contains(keys(var.service_accounts), each.key) ? [var.service_accounts[each.key]] : []
    content {
      email  = service_account.value.email
      scopes = ["cloud-platform"]
    }
  }

  metadata = merge(
    {
      enable-oslogin         = "TRUE"
      block-project-ssh-keys = "TRUE"
    },
    each.key == "bastion" ? { startup-script = local.bastion_startup_script } : {}
  )
}
