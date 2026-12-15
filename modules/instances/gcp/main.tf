locals {
  instances = { for name, vm in var.instances : name => vm if vm.cloud == "gcp" }
}

# image in config.json is "<project>/<family>"
data "google_compute_image" "image" {
  for_each = toset([for vm in local.instances : vm.image])

  project = split("/", each.value)[0]
  family  = split("/", each.value)[1]
}

resource "google_compute_instance" "vm" {
  for_each = local.instances

  name         = each.key
  machine_type = each.value.machine_type
  zone         = each.value.zone
  tags         = each.value.tags
  # the bastion is a Tailscale subnet router: it forwards packets that are not its own
  can_ip_forward = each.value.role == "bastion"

  boot_disk {
    initialize_params {
      image = data.google_compute_image.image[each.value.image].self_link
      size  = each.value.disk_size_gb
      type  = each.value.disk_type
    }
  }

  network_interface {
    subnetwork = var.subnet_ids[each.value.subnet]

    # an external IP only for VMs in the public subnet
    dynamic "access_config" {
      for_each = each.value.public_ip ? [1] : []

      content {}
    }
  }

  metadata = {
    ssh-keys               = "${var.access["gcp"].user}:${var.access["gcp"].public_key}"
    block-project-ssh-keys = "true"
  }

  # No permissions are set here: what the account may do is defined by its IAM roles (modules/iam)
  dynamic "service_account" {
    for_each = [for name, email in var.service_accounts : email if name == each.key]

    content {
      email  = service_account.value
      scopes = ["cloud-platform"]
    }
  }

  # Changing the service account (or the machine type) of a running VM: stop, change, start
  allow_stopping_for_update = true

  shielded_instance_config {
    enable_secure_boot          = each.value.secure_boot
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  labels = {
    project = var.name
    role    = each.value.role
  }

  # A new image in the family must not recreate the VMs.
  # To update the image deliberately: terraform apply -replace=<instance address>
  lifecycle {
    ignore_changes = [boot_disk[0].initialize_params[0].image]
  }
}
